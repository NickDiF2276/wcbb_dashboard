# WCBB Player Rankings Dashboard

A daily-refreshing dashboard of the best players in D-I women's college basketball, 2026-27, overall and by conference. GitHub Actions rebuilds and republishes it every morning.

## Layout

```
.github/workflows/update.yml   daily job: build data -> render -> publish to GitHub Pages
dashboard/build_data.R         downloads box scores, scores players, writes data/
dashboard/index.qmd            the Quarto dashboard
dashboard/inputs/              static inputs exported from the analysis project
export_inputs.R                run once in the analysis project to fill dashboard/inputs/
```

## One-time setup

1. Unzip this folder into your analysis project, then run `export_inputs.R` after 07 and 08. That fills `dashboard/inputs/` with three files.
2. Create a **public** GitHub repo and push this folder to it. Pages on a private repo needs a paid plan or GitHub Education.
3. In the repo, go to **Settings → Pages → Build and deployment → Source** and choose **GitHub Actions**.
4. In the **Actions** tab, open **Update rankings → Run workflow** to run it once by hand. After it succeeds, the page URL appears on the run summary and under Settings → Pages.

After that it runs every morning at about 6:17am ET.

## Test locally first (optional)

```r
setwd("wcbb-dashboard/dashboard")
source("build_data.R")
quarto::quarto_render("index.qmd")   # or run `quarto render index.qmd` in a terminal
```

## Maintenance

- **Conference changes:** update `conference_overrides.csv` in the analysis project, rerun 08 and `export_inputs.R`, then commit `dashboard/inputs/conf_map.csv`.
- **Paused schedules:** GitHub pauses scheduled workflows in public repos after 60 days with no commits. If the dashboard stops updating, re-enable the workflow in the Actions tab or push any commit.
- **New season:** change `SEASON` in `build_data.R` and refresh the inputs.
