# export_inputs.R
# Run ONCE in your analysis project, right after 07 and 08 (needs `keep` and
# `conf_map` in memory, and coefficients.csv on disk). Writes the three static
# files the daily build needs. Rerun it whenever you change the conference
# overrides or refit the coefficients, then commit the new files.

OUT <- "wcbb-dashboard/dashboard/inputs"   # adjust if you put the repo elsewhere

stopifnot(exists("keep"), exists("conf_map"), file.exists("coefficients.csv"))
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

file.copy("coefficients.csv", file.path(OUT, "coefficients.csv"), overwrite = TRUE)
write.csv(data.frame(team = keep), file.path(OUT, "d1_teams.csv"), row.names = FALSE)
write.csv(conf_map[, c("team", "conf")], file.path(OUT, "conf_map.csv"), row.names = FALSE)

cat("wrote coefficients.csv, d1_teams.csv (", length(keep), " teams), conf_map.csv (",
    nrow(conf_map), " teams) to ", OUT, "\n", sep = "")
