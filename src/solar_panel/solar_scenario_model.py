"""Fit and inspect a simple smooth stochastic model for aggregate GB solar PV.

The model is a seasonal half-hour capacity-factor shape multiplied by one
random daily amplitude drawn from comparable historical months.
"""

import csv
import datetime as dt
import json
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

from benchmark_reconstruction import fit_profile, read_arrays


HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
WINDOW_DAYS = 45
EXAMPLE_DATES = ("2025-01-14", "2025-07-01")


def calendar_date(year: int, day_index: int) -> dt.date:
    return (dt.date(2023, 1, 1) + dt.timedelta(days=day_index)).replace(year=year)


def fit_amplitude(power: np.ndarray, capacity: np.ndarray, shape: np.ndarray) -> float:
    """Least-squares daily amplitude, used only to describe historical days."""
    reference = capacity * shape
    return float(np.dot(power, reference) / np.dot(reference, reference))


def generate_day(shape: np.ndarray, capacity: np.ndarray,
                 amplitudes: np.ndarray) -> np.ndarray:
    """Return N smooth half-hour profiles, bounded by installed capacity."""
    fraction = np.clip(amplitudes[:, None] * shape[None, :], 0, 1)
    return fraction * capacity[None, :]


def fit_feature_bank(fractions, capacities, powers, training_years):
    shape = fit_profile([fractions[y] for y in training_years], WINDOW_DAYS, "mean")
    bank = defaultdict(list)
    feature_rows = []
    for year in (2023, 2024, 2025):
        for day in range(365):
            power = powers[year][day]
            if not np.isfinite(power).all():
                continue
            date = calendar_date(year, day)
            capacity = capacities[year][day]
            active = np.flatnonzero(power / capacity > 0.005)
            amplitude = fit_amplitude(power, capacity, shape[day])
            feature_rows.append({
                "date": date.isoformat(),
                "month": date.month,
                "energy_gwh": round(float(np.sum(power) * 0.5 / 1000), 4),
                "peak_gw": round(float(np.max(power) / 1000), 4),
                "peak_period": int(np.argmax(power) + 1),
                "first_active_period": int(active[0] + 1) if len(active) else "",
                "last_active_period": int(active[-1] + 1) if len(active) else "",
                "max_half_hour_ramp_fraction": round(
                    float(np.max(np.abs(np.diff(power / capacity)))), 5
                ),
                "fitted_daily_amplitude": round(amplitude, 5),
            })
            if year in training_years:
                bank[date.month].append(amplitude)
    return shape, {month: np.array(values) for month, values in bank.items()}, feature_rows


def main():
    fractions, capacities, powers, _ = read_arrays()
    # Use 2023–24 to check feature distributions against untouched 2025.
    shape, bank, features = fit_feature_bank(
        fractions, capacities, powers, (2023, 2024)
    )
    with (DATA / "daily_solar_features_2023_2025.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(features[0]))
        writer.writeheader()
        writer.writerows(features)

    # Once the 2025 check is recorded, refit using every available year for
    # future scenario generation. These files are the deployable model inputs.
    final_shape, _, final_features = fit_feature_bank(
        fractions, capacities, powers, (2023, 2024, 2025)
    )
    with (DATA / "solar_model_shape_2023_2025.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(("month_day", "settlement_period", "mean_capacity_factor"))
        for day in range(365):
            month_day = calendar_date(2023, day).strftime("%m-%d")
            for period in range(48):
                writer.writerow((month_day, period + 1,
                                 round(float(final_shape[day, period]), 6)))
    with (DATA / "solar_model_amplitudes_2023_2025.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(("date", "month", "fitted_daily_amplitude"))
        for row in final_features:
            writer.writerow((row["date"], row["month"],
                             row["fitted_daily_amplitude"]))

    rng = np.random.default_rng(17)
    observed_by_month = defaultdict(list)
    simulated_by_month = defaultdict(list)
    for day in range(365):
        actual = powers[2025][day]
        if not np.isfinite(actual).all():
            continue
        date = calendar_date(2025, day)
        draws = rng.choice(bank[date.month], size=200, replace=True)
        curves = generate_day(shape[day], capacities[2025][day], draws)
        observed_by_month[date.month].append(float(np.sum(actual) * 0.5 / 1000))
        simulated_by_month[date.month].extend(
            (np.sum(curves, axis=1) * 0.5 / 1000).tolist()
        )
    monthly = []
    for month in range(1, 13):
        obs = np.array(observed_by_month[month])
        sim = np.array(simulated_by_month[month])
        monthly.append({
            "month": month,
            "observed_days": len(obs),
            "observed_mean_gwh": round(float(np.mean(obs)), 3),
            "simulated_mean_gwh": round(float(np.mean(sim)), 3),
            "observed_p10_gwh": round(float(np.quantile(obs, 0.1)), 3),
            "simulated_p10_gwh": round(float(np.quantile(sim, 0.1)), 3),
            "observed_p90_gwh": round(float(np.quantile(obs, 0.9)), 3),
            "simulated_p90_gwh": round(float(np.quantile(sim, 0.9)), 3),
        })
    with (DATA / "solar_scenario_validation_2025.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(monthly[0]))
        writer.writeheader()
        writer.writerows(monthly)

    fig, axes = plt.subplots(1, 2, figsize=(11, 4.5), layout="constrained")
    for ax, date_text in zip(axes, EXAMPLE_DATES):
        date = dt.date.fromisoformat(date_text)
        day = (date.replace(year=2023) - dt.date(2023, 1, 1)).days
        draws = rng.choice(bank[date.month], size=500, replace=True)
        curves = generate_day(shape[day], capacities[2025][day], draws) / 1000
        x = np.arange(1, 49)
        ax.fill_between(x, np.quantile(curves, 0.1, axis=0),
                        np.quantile(curves, 0.9, axis=0),
                        color="#92b7dd", alpha=0.5, label="Model 10–90%")
        ax.plot(x, np.median(curves, axis=0), color="#1d5f9f",
                lw=1.8, label="Model median")
        ax.plot(x, powers[2025][day] / 1000, color="#d97320",
                lw=1.8, label="2025 estimated outturn")
        ax.set(title=date_text, xlabel="Settlement period",
               ylabel="Aggregate solar power (GW)", xlim=(1, 48), ylim=(0, 15))
        ax.grid(alpha=0.2)
    axes[0].legend(loc="upper left")
    fig.suptitle("Smooth solar scenarios from historical daily amplitudes")
    fig.savefig(DATA / "solar_scenario_examples_2025.png", dpi=180)
    plt.close(fig)

    report = {
        "model": "capacity × seasonal smooth shape × random daily amplitude",
        "training_years": [2023, 2024],
        "validation_year": 2025,
        "complete_training_days": sum(
            int(np.isfinite(powers[y]).all(axis=1).sum()) for y in (2023, 2024)
        ),
        "final_parameter_days": len(final_features),
        "monthly_mean_absolute_energy_difference_gwh": round(
            float(np.mean([
                abs(r["observed_mean_gwh"] - r["simulated_mean_gwh"])
                for r in monthly
            ])), 3
        ),
        "interpretation": "Distribution check, not same-day forecast accuracy",
    }
    (DATA / "solar_scenario_model_summary.json").write_text(
        json.dumps(report, indent=2) + "\n"
    )
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
