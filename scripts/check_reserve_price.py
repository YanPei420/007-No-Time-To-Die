"""Check the 2025 GB positive Balancing Reserve price using NESO summaries.

Run without arguments to fetch both CSVs, or pass two local CSV paths in
chronological order. Uses only the Python 3 standard library.
"""
import csv
import io
import sys
from datetime import datetime, timedelta
from decimal import Decimal
from statistics import median
from urllib.request import urlopen

SOURCES = (
    "https://api.neso.energy/datastore/dump/1b3f2ee1-74a0-4939-a5a3-f01f19e663e4",
    "https://api.neso.energy/dataset/291e3c28-75f2-4a8f-b5f5-008bebaac368/"
    "resource/be55ee51-b79e-47da-b71e-a0f8865d9d66/download/"
    "neso-response-reserve-results-summary-fy2025-archive.csv",
)
START = datetime(2025, 1, 1)
END = datetime(2026, 1, 1)
STEP = timedelta(minutes=30)


def read_prices(sources):
    prices = {}
    for source in sources:
        stream = urlopen(source, timeout=90) if source in SOURCES else open(source, "rb")
        with io.TextIOWrapper(stream, encoding="utf-8-sig", newline="") as f:
            before = len(prices)
            for row in csv.DictReader(f):
                if row["auctionProduct"] != "PBR":
                    continue
                t = datetime.fromisoformat(row["deliveryStart"])
                if not START <= t < END:
                    continue
                if t in prices or datetime.fromisoformat(row["deliveryEnd"]) != t + STEP:
                    raise ValueError(f"Duplicate or invalid period at {t}")
                price = Decimal(row["clearingPrice"])
                if not price.is_finite() or Decimal(row["clearedVolume"]) <= 0:
                    raise ValueError(f"Check the price or volume at {t}")
                prices[t] = price
            print(f"{len(prices) - before:,} intervals from {source}")
    expected = {START + i * STEP for i in range((END - START) // STEP)}
    if prices.keys() != expected:
        raise ValueError("Expected exactly one PBR price per half-hour in 2025")
    return prices


if __name__ == "__main__":
    if len(sys.argv) not in (1, 3):
        sys.exit("Usage: python check_reserve_price.py [early.csv late.csv]")
    try:
        data = read_prices(sys.argv[1:] or SOURCES)
    except OSError:
        sys.exit("Cannot read auction data. Check the network or local file paths.")
    except (KeyError, csv.Error, ArithmeticError, TypeError, UnicodeError):
        sys.exit("Invalid auction data. Check the column names, encoding and values.")
    except ValueError as error:
        sys.exit(str(error))
    values = list(data.values())
    mean = sum(values) / len(values)
    print(f"2025 PBR (GBP/MW/h): mean {mean:.6f}, median {median(values):.2f}")
    print(f"Rounded holding cost (GBP/MW/h): {round(mean)}")
