# build_data.R
# Runs every morning on GitHub Actions. Downloads the current season's box
# scores, scores every player with the fitted coefficients, adjusts for
# schedule, and writes data/rankings.csv for the dashboard.
# Same logic as 07_current_season.R; only 2026-27 games are used.

suppressPackageStartupMessages({
  library(dplyr)
  library(arrow)
})

SEASON     <- 2027      # wehoop labels a season by its ending year
LAMBDA     <- 0.10
POSS_SCALE <- 1.056     # box o_poss runs above RAPM's off_poss, which the betas were fit on
MIN_POSS   <- 300

URL <- sprintf(paste0("https://github.com/sportsdataverse/sportsdataverse-data/",
                      "releases/download/ncaa_wbb_player_box/ncaa_wbb_player_box_%d.parquet"),
               SEASON)

FEATURES <- c("pts_100","orb_100","drb_100","ast_100","stl_100","blk_100",
              "tov_100","pf_100","ts_pct","usg_100","tpar","ftr","rimr")

# ---- static inputs (exported once from the analysis project) -----------
ctab     <- read.csv("inputs/coefficients.csv", stringsAsFactors = FALSE)
keep     <- read.csv("inputs/d1_teams.csv",     stringsAsFactors = FALSE)$team
conf_map <- read.csv("inputs/conf_map.csv",     stringsAsFactors = FALSE)

# ---- download ------------------------------------------------------------
tmp <- tempfile(fileext = ".parquet")
download.file(URL, tmp, mode = "wb", quiet = TRUE)
pb <- read_parquet(tmp)
stopifnot(nrow(pb) > 0, mean(is.na(pb$pts)) < 0.05)

# ---- players: totals -> per 100 -> BPM ---------------------------------
score_with <- function(df, col) {
  b <- setNames(ctab[[col]], ctab$feature)
  as.numeric(b[["(Intercept)"]] + as.matrix(df[, FEATURES]) %*% b[FEATURES])
}

ps <- pb |>
  group_by(player_id) |>
  summarise(
    name  = first(na.omit(coalesce(clean_name, player))),
    team  = names(sort(table(team), decreasing = TRUE))[1],
    games = n_distinct(contest_id),
    poss  = sum(o_poss, na.rm = TRUE) / POSS_SCALE,
    across(c(pts, orb, drb, ast, stl, blk, tov, pf, fga, fta, tpa, tpm, rima),
           ~ sum(.x, na.rm = TRUE)),
    .groups = "drop"
  ) |>
  filter(poss > 0, team %in% keep) |>
  mutate(
    den = 100 / poss,
    pts_100 = pts * den, orb_100 = orb * den, drb_100 = drb * den,
    ast_100 = ast * den, stl_100 = stl * den, blk_100 = blk * den,
    tov_100 = tov * den, pf_100  = pf  * den,
    tsa     = fga + 0.44 * fta,
    ts_pct  = if_else(tsa > 0, pts / (2 * tsa), NA_real_),
    usg_100 = (tsa + tov) * den,
    tpar    = if_else(fga > 0, tpa  / fga, NA_real_),
    ftr     = if_else(fga > 0, fta  / fga, NA_real_),
    rimr    = if_else(fga > 0, rima / fga, NA_real_)
  ) |>
  filter(if_all(all_of(FEATURES), ~ !is.na(.x)))

ps$obpm <- score_with(ps, "off_beta")
ps$dbpm <- score_with(ps, "def_beta")
ps$bpm  <- ps$obpm + ps$dbpm

# ---- team ratings + opponent strength ----------------------------------
tg <- pb |>
  group_by(contest_id, team) |>
  summarise(pts = sum(pts, na.rm = TRUE),
            poss = sum(o_poss, na.rm = TRUE) / 5, .groups = "drop") |>
  group_by(contest_id) |>
  filter(n() == 2) |>
  mutate(opp = rev(team), pts_allow = rev(pts), opp_poss = rev(poss)) |>
  ungroup() |>
  filter(poss > 40, opp_poss > 40, team %in% keep, opp %in% keep)

lg  <- 100 * sum(tg$pts) / sum(tg$poss)
raw <- tg |>
  group_by(team) |>
  summarise(raw_oe = 100 * sum(pts) / sum(poss),
            raw_de = 100 * sum(pts_allow) / sum(opp_poss), .groups = "drop")

team_str <- tg |>
  left_join(raw |> select(opp = team, opp_oe = raw_oe, opp_de = raw_de), by = "opp") |>
  group_by(team) |>
  summarise(raw_oe = 100 * sum(pts) / sum(poss),
            raw_de = 100 * sum(pts_allow) / sum(opp_poss),
            sched_de = mean(opp_de), sched_oe = mean(opp_oe), .groups = "drop") |>
  mutate(adj_em = (raw_oe - (sched_de - lg)) - (raw_de - (sched_oe - lg)))

opp_str <- pb |>
  select(contest_id, player_id, team, o_poss) |>
  inner_join(tg |> select(contest_id, team, opp), by = c("contest_id", "team")) |>
  inner_join(team_str |> select(opp = team, opp_em = adj_em), by = "opp") |>
  filter(o_poss > 0) |>
  group_by(player_id) |>
  summarise(opp_strength = weighted.mean(opp_em, o_poss), .groups = "drop")

# ---- rank ----------------------------------------------------------------
rankings <- ps |>
  left_join(opp_str, by = "player_id") |>
  mutate(bpm_adj = bpm + LAMBDA *
           (opp_strength - weighted.mean(opp_strength, poss, na.rm = TRUE))) |>
  filter(poss >= MIN_POSS, !is.na(bpm_adj)) |>
  left_join(conf_map, by = "team") |>
  mutate(conf = coalesce(conf, "Unknown"), poss_pg = poss / games) |>
  arrange(desc(bpm_adj)) |>
  mutate(rank = row_number()) |>
  group_by(conf) |>
  mutate(conf_rank = row_number()) |>
  ungroup() |>
  select(rank, conf_rank, name, team, conf, games, poss_pg, ts_pct,
         obpm, dbpm, bpm, opp_strength, bpm_adj) |>
  mutate(across(where(is.double), ~ round(.x, 2)))

dir.create("data", showWarnings = FALSE)
write.csv(rankings, "data/rankings.csv", row.names = FALSE)

latest <- max(as.Date(pb$game_date, format = "%m/%d/%Y"), na.rm = TRUE)
writeLines(format(latest, "%b %d, %Y"), "data/latest_game.txt")
writeLines(format(Sys.time(), "%b %d, %Y %I:%M %p", tz = "America/New_York"),
           "data/updated.txt")

cat("ranked", nrow(rankings), "players | games through", format(latest), "\n")
