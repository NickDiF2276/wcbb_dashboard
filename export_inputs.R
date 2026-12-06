OUT <- "wcbb-dashboard/dashboard/inputs"   

stopifnot(exists("keep"), exists("conf_map"), file.exists("coefficients.csv"))
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

file.copy("coefficients.csv", file.path(OUT, "coefficients.csv"), overwrite = TRUE)
write.csv(data.frame(team = keep), file.path(OUT, "d1_teams.csv"), row.names = FALSE)
write.csv(conf_map[, c("team", "conf")], file.path(OUT, "conf_map.csv"), row.names = FALSE)

cat("wrote coefficients.csv, d1_teams.csv (", length(keep), " teams), conf_map.csv (",
    nrow(conf_map), " teams) to ", OUT, "\n", sep = "")
