"""Calendar-only GB embedded-PV reconstruction with chronological validation.

Prediction inputs: settlement date/period and installed capacity. The target
day's PV outturn is never used to make its prediction.
"""

import csv
import datetime as dt
import json
from pathlib import Path

import numpy as np


HERE = Path(__file__).resolve().parent
SOURCE = HERE / "data" / "neso_embedded_solar_2023_2025.csv"
PAIRS = HERE / "data" / "neso_solar_day_ahead_examples_2025.csv"
PREDICTIONS = HERE / "data" / "calendar_reconstruction_2025.csv"
METRICS = HERE / "data" / "reconstruction_metrics.json"
WINDOWS = (3, 7, 14, 21, 30, 45, 60)


def calendar_day(date: dt.date) -> int | None:
    """Map month/day to a non-leap index, omitting 29 February."""
    if date.month == 2 and date.day == 29:
        return None
    return (date.replace(year=2023) - dt.date(2023, 1, 1)).days


def read_arrays():
    fractions = {y: np.full((365, 48), np.nan) for y in (2023, 2024, 2025)}
    capacities = {y: np.full((365, 48), np.nan) for y in (2023, 2024, 2025)}
    powers = {y: np.full((365, 48), np.nan) for y in (2023, 2024, 2025)}
    with SOURCE.open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    counts = {}
    for row in rows:
        key = row["settlement_date"]
        counts[key] = counts.get(key, 0) + 1
    omitted = sorted(k for k, count in counts.items() if count != 48)
    for row in rows:
        date = dt.date.fromisoformat(row["settlement_date"])
        day = calendar_day(date)
        if day is None or counts[row["settlement_date"]] != 48:
            continue
        period = int(row["settlement_period"]) - 1
        capacity = float(row["embedded_capacity_mw"])
        power = float(row["embedded_solar_mw"])
        fractions[date.year][day, period] = power / capacity
        capacities[date.year][day, period] = capacity
        powers[date.year][day, period] = power
    return fractions, capacities, powers, omitted


def fit_profile(training: list[np.ndarray], window: int, statistic: str):
    stack = np.stack(training)
    profile = np.full((365, 48), np.nan)
    for day in range(365):
        neighbours = (day + np.arange(-window, window + 1)) % 365
        samples = stack[:, neighbours, :].reshape(-1, 48)
        if statistic == "mean":
            profile[day] = np.nanmean(samples, axis=0)
        else:
            profile[day] = np.nanmedian(samples, axis=0)
    return np.clip(profile, 0, 1)


def predict(profile: np.ndarray, capacity: np.ndarray):
    return np.clip(profile * capacity, 0, capacity)


def scores(actual: np.ndarray, predicted: np.ndarray, active_override=None):
    valid = np.isfinite(actual) & np.isfinite(predicted)
    if active_override is None:
        active = valid & ((actual > 100) | (predicted > 100))
    else:
        active = valid & active_override
    error = predicted - actual
    return {
        "all_periods": int(valid.sum()),
        "active_periods": int(active.sum()),
        "mae_all_mw": round(float(np.mean(np.abs(error[valid]))), 2),
        "mae_active_mw": round(float(np.mean(np.abs(error[active]))), 2),
        "rmse_active_mw": round(float(np.sqrt(np.mean(error[active] ** 2))), 2),
        "bias_active_mw": round(float(np.mean(error[active])), 2),
    }


def main():
    fractions, capacities, powers, omitted = read_arrays()
    validation = []
    for statistic in ("mean", "median"):
        for window in WINDOWS:
            profile = fit_profile([fractions[2023]], window, statistic)
            result = scores(powers[2024], predict(profile, capacities[2024]))
            validation.append((result["mae_active_mw"], statistic, window, result))
    validation.sort(key=lambda x: x[0])
    _, statistic, window, validation_scores = validation[0]

    profile = fit_profile([fractions[2023], fractions[2024]], window, statistic)
    estimate = predict(profile, capacities[2025])
    test_scores = scores(powers[2025], estimate)

    with PREDICTIONS.open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(("settlement_date", "settlement_period", "capacity_mw",
                         "estimated_outturn_mw", "calendar_model_mw"))
        for day in range(365):
            date = dt.date(2025, 1, 1) + dt.timedelta(days=day)
            for period in range(48):
                if np.isfinite(powers[2025][day, period]):
                    writer.writerow((date.isoformat(), period + 1,
                                     round(capacities[2025][day, period], 3),
                                     round(powers[2025][day, period], 3),
                                     round(estimate[day, period], 3)))

    lookup = {}
    with PREDICTIONS.open(newline="") as handle:
        for row in csv.DictReader(handle):
            lookup[(row["settlement_date"], int(row["settlement_period"]))] = float(
                row["calendar_model_mw"]
            )
    with PAIRS.open(newline="") as handle:
        pairs = list(csv.DictReader(handle))
    sample_actual = np.array([float(r["estimated_outturn_mw"]) for r in pairs])
    sample_forecast = np.array([float(r["forecast_mw"]) for r in pairs])
    sample_calendar = np.array([
        lookup[(r["settlement_date"], int(r["settlement_period"]))] for r in pairs
    ])
    common_active = (
        (sample_actual > 100) | (sample_forecast > 100) | (sample_calendar > 100)
    )
    report = {
        "meaning": "2025 held-out reconstruction using only calendar and capacity",
        "selection": "2023 train, 2024 validation, lowest active-period MAE",
        "selected_statistic": statistic,
        "selected_day_window": window,
        "validation_2024": validation_scores,
        "test_2025": test_scores,
        "four_example_days_calendar": scores(
            sample_actual, sample_calendar, common_active
        ),
        "four_example_days_neso_prior_noon": scores(
            sample_actual, sample_forecast, common_active
        ),
        "omitted_clock_change_dates": omitted,
        "active_metric": "actual > 100 MW or prediction > 100 MW",
        "four_day_comparison_active_metric": (
            "common mask: actual, calendar model, or NESO forecast > 100 MW"
        ),
    }
    METRICS.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
