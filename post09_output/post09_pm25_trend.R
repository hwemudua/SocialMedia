# Post 9: Virginia's fine-particle air pollution (PM2.5), 2000 to the latest year
# Source: EPA Air Quality System (AQS) annual summary files, by monitor. No API key needed.
#   Download page (if a URL below fails): https://aqs.epa.gov/aqsweb/airdata/download_files.html
# Needs: install.packages(c("ggplot2","ggrepel"))

library(ggplot2); library(ggrepel)

out <- "post09_output"; dir.create(out, showWarnings = FALSE)
blue <- "#1F5A99"; grey <- "#6B7280"; lightblue <- "#9DB9D9"
years <- 2000:2025            # years EPA has not published yet are skipped automatically

# ---- 1. Download each year's annual summary and keep PM2.5 annual means ---------
get_year <- function(yr) {
  f <- tempfile(fileext = ".zip")
  u <- sprintf("https://aqs.epa.gov/aqsweb/airdata/annual_conc_by_monitor_%d.zip", yr)
  ok <- tryCatch({ download.file(u, f, mode = "wb", quiet = TRUE); TRUE },
                 error = function(e) FALSE, warning = function(w) FALSE)
  if (!ok) return(NULL)
  d <- read.csv(unz(f, sprintf("annual_conc_by_monitor_%d.csv", yr)),
                check.names = FALSE, stringsAsFactors = FALSE)
  unlink(f)
  d
}

pieces <- list()
for (yr in years) {
  d <- get_year(yr)
  if (is.null(d)) { cat(yr, ": not available, skipped\n"); next }
  keep <- d$`Parameter Code` == 88101 &                              # PM2.5, federal reference/equivalent monitors
          d$`Sample Duration` == "24 HOUR" &
          grepl("Annual", d$`Pollutant Standard`, ignore.case = TRUE) &
          d$`Completeness Indicator` == "Y" &                        # monitor met EPA's completeness rules
          !grepl("Excluded", d$`Event Type`) &                       # keep all measured data, including smoke events
          toupper(d$`State Name`) %in% toupper(c(state.name, "District of Columbia"))
  d <- d[keep, ]
  d$site <- paste(d$`State Code`, d$`County Code`, d$`Site Num`, sep = "-")
  s <- aggregate(`Arithmetic Mean` ~ site + `State Name` + `County Name` + Year, data = d, FUN = mean)
  names(s) <- c("site", "state", "county", "Year", "pm25")
  pieces[[as.character(yr)]] <- s
  cat(yr, ": ", nrow(s), "monitoring sites\n")
}
all <- do.call(rbind, pieces)
stopifnot("No data downloaded. Check your internet connection or the EPA download page." = nrow(all) > 0)
va <- all[all$state == "Virginia", ]

# ---- 2. Yearly summary ----------------------------------------------------------
sm <- data.frame(Year = sort(unique(all$Year)))
sm$us_mean <- sapply(sm$Year, function(y) mean(all$pm25[all$Year == y]))
sm$va_mean <- sapply(sm$Year, function(y) mean(va$pm25[va$Year == y]))
sm$va_min  <- sapply(sm$Year, function(y) min(va$pm25[va$Year == y]))
sm$va_max  <- sapply(sm$Year, function(y) max(va$pm25[va$Year == y]))
sm$va_n    <- sapply(sm$Year, function(y) sum(va$Year == y))
sm$us_n    <- sapply(sm$Year, function(y) sum(all$Year == y))
write.csv(sm, file.path(out, "pm25_virginia_vs_us_by_year.csv"), row.names = FALSE)
write.csv(va,  file.path(out, "pm25_virginia_sites_by_year.csv"), row.names = FALSE)
print(round(sm, 1))

first <- min(sm$Year); last <- max(sm$Year)
v1 <- sm$va_mean[sm$Year == first]; v2 <- sm$va_mean[sm$Year == last]
pct <- 100 * (v1 - v2) / v1
cat(sprintf("\nVirginia average: %.1f (%d) -> %.1f (%d), down %.0f%%\n", v1, first, v2, last, pct))

# Check: is the drop just because the set of monitors changed? Compare the same sites in both years.
same <- intersect(va$site[va$Year == first], va$site[va$Year == last])
same_txt <- ""
if (length(same) > 0) {
  a <- mean(va$pm25[va$Year == first & va$site %in% same]); b <- mean(va$pm25[va$Year == last & va$site %in% same])
  cat(sprintf("Same %d monitors in both years: %.1f -> %.1f, down %.0f%%\n", length(same), a, b, 100 * (a - b) / a))
  same_txt <- sprintf(" The %d monitors that reported in both years show a %.0f%% drop.", length(same), 100 * (a - b) / a)
} else cat("No Virginia monitor reported in both the first and last year.\n")
n1 <- sm$va_n[sm$Year == first]; n2 <- sm$va_n[sm$Year == last]

# ---- 3. Chart A: the trend ------------------------------------------------------
theme_post <- theme_minimal(base_size = 13) +
  theme(plot.title = element_text(face = "bold", size = 17), plot.subtitle = element_text(colour = "#444444"),
        plot.caption = element_text(colour = grey, size = 9, hjust = 0), panel.grid.minor = element_blank())

pA <- ggplot(sm, aes(Year)) +
  geom_hline(yintercept = 9,  colour = grey, linetype = "dashed") +
  geom_hline(yintercept = 12, colour = grey, linetype = "dotted") +
  geom_ribbon(aes(ymin = va_min, ymax = va_max), fill = lightblue, alpha = 0.35) +
  geom_line(aes(y = us_mean), colour = grey, linewidth = 1.1) +
  geom_line(aes(y = va_mean), colour = blue, linewidth = 1.5) +
  annotate("text", x = last + 0.4, y = v2, label = "Virginia", colour = blue, fontface = "bold", hjust = 0, size = 4.2) +
  annotate("text", x = last + 0.4, y = sm$us_mean[sm$Year == last], label = "U.S.", colour = grey, fontface = "bold", hjust = 0, size = 4.2) +
  annotate("text", x = last + 0.4, y = 9,  label = "Limit: 9.0 (since 2024)", colour = grey, hjust = 0, vjust = 1.5, size = 3.5) +
  annotate("text", x = last + 0.4, y = 12, label = "Old limit: 12.0 (2012-2023)", colour = grey, hjust = 0, vjust = -0.5, size = 3.5) +
  scale_x_continuous(breaks = seq(2000, 2025, 5), expand = expansion(mult = c(0.02, 0.02))) +
  coord_cartesian(xlim = c(2000, last + 6), clip = "off") +
  scale_y_continuous(limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  labs(title = if (pct >= 50) sprintf("Virginia's fine-particle air pollution has fallen by more than half since %d", first)
               else sprintf("Virginia's fine-particle air pollution is down about %.0f%% since %d", pct, first),
       subtitle = "Average annual PM2.5 across monitors (micrograms per cubic meter). Shaded band: lowest to highest Virginia monitor.",
       x = NULL, y = "PM2.5, annual average",
       caption = paste0("Source: EPA Air Quality System, annual summaries by monitor. Averages of monitor annual means, not official compliance values.\n",
                        "Virginia monitors with complete data: ", n1, " in ", first, ", ", n2, " in ", last, ".", same_txt)) +
  theme_post
ggsave(file.path(out, "09a_pm25_trend.png"), pA, width = 12, height = 6.75, dpi = 100, bg = "white")

# ---- 4. Chart B: each Virginia monitor vs. the current limit (approximate) ---------
s3 <- va[va$Year %in% (last - 2):last, ]
cnt <- table(s3$site); ok <- names(cnt)[cnt == 3]
if (length(ok) > 0) {
  dv <- aggregate(pm25 ~ site + county, s3[s3$site %in% ok, ], mean)
  dv$label <- ifelse(duplicated(dv$county) | duplicated(dv$county, fromLast = TRUE),
                     paste0(dv$county, " (", sub(".*-", "", dv$site), ")"), dv$county)
  dv$label <- factor(dv$label, levels = dv$label[order(dv$pm25)])
  pB <- ggplot(dv, aes(pm25, label)) +
    geom_vline(xintercept = 9, colour = grey, linetype = "dashed") +
    geom_point(colour = blue, size = 3.4) +
    geom_text(aes(label = sprintf("%.1f", pm25)), hjust = -0.7, size = 3.6, colour = "#222222") +
    annotate("text", x = 9, y = Inf, label = "Federal limit: 9.0", colour = grey, hjust = 1.08, vjust = 1.6, size = 3.8) +
    scale_x_continuous(limits = c(0, 10), breaks = 0:10) +
    labs(title = if (all(dv$pm25 < 9)) sprintf("Every Virginia monitor with complete data is under the limit, %d-%d", last - 2, last)
                 else sprintf("Virginia monitors against the current limit, %d-%d", last - 2, last),
         subtitle = "Three-year average of each monitor's annual PM2.5 (micrograms per cubic meter), the form the federal limit uses",
         x = NULL, y = NULL,
         caption = "Source: EPA Air Quality System. Approximate: EPA's official calculation weights by quarter and rounds. Only monitors with complete data in all three years." ) +
    theme_post + theme(panel.grid.major.y = element_blank())
  ggsave(file.path(out, "09b_pm25_monitors_vs_limit.png"), pB, width = 12, height = 6.75, dpi = 100, bg = "white")
  cat("\nMonitors above 9.0 (3-year average):", sum(dv$pm25 > 9), "of", nrow(dv), "\n")
}
cat("\nDone. Charts and CSVs are in", out, "\n")
