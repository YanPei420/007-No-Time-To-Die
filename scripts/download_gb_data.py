#!/usr/bin/env python3
"""Download GB electricity research inputs, with resumable provenance sidecars.

Requires requests. Raw API JSON is gzip-compressed without changing its contents.
Run from any directory; outputs default to this repository's data/gb directory.
"""
import argparse
import calendar
import concurrent.futures
import datetime as dt
import gzip
import hashlib
import json
import time
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parents[1] / 'data' / 'gb'
API = 'https://data.elexon.co.uk/bmrs/api/v1/'


def download(relative, url, params=None, date_range=None):
    path = ROOT / relative
    sidecar = path.with_name(path.name + '.meta.json')
    if path.exists() and sidecar.exists():
        return json.loads(sidecar.read_text())
    path.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(6):
        try:
            response = requests.get(url, params=params, timeout=(30, 240))
            response.raise_for_status()
            content = response.content
            details = {}
            if '.json' in path.name:
                body = response.json()
                rows = body if isinstance(body, list) else body.get('data')
                if isinstance(rows, list):
                    details['rows'] = len(rows)
                    dates = sorted({r['settlementDate'] for r in rows if r.get('settlementDate')})
                    if dates:
                        details['date_min'], details['date_max'] = dates[0], dates[-1]
                        details['days'] = len(dates)
                        if date_range and not (date_range[0] <= dates[0] <= dates[-1] <= date_range[1]):
                            raise ValueError(f'Unexpected returned dates: {dates[0]}..{dates[-1]}')
                        details['periods_per_day'] = {
                            day: len({r.get('settlementPeriod') for r in rows if r.get('settlementDate') == day})
                            for day in dates
                        }
                    if rows and 'bmUnit' in rows[0]:
                        details['bm_units'] = len({r.get('bmUnit') for r in rows})
                    if rows and 'settlementRunType' in rows[0]:
                        details['settlement_runs'] = sorted({r.get('settlementRunType') or '' for r in rows})
                del body, rows
            if path.suffix == '.gz':
                content = gzip.compress(content, compresslevel=5, mtime=0)
            temp = path.with_name(path.name + '.part')
            temp.write_bytes(content)
            temp.replace(path)
            meta = dict(path=str(path.relative_to(ROOT)), url=response.url,
                        retrieved_at_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
                        bytes=len(content), sha256=hashlib.sha256(content).hexdigest(),
                        requested_date_range=date_range, **details)
            sidecar.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + '\n')
            return meta
        except Exception as exc:
            if attempt == 5:
                raise
            print(f'RETRY {relative}: {type(exc).__name__}: {str(exc)[:180]}', flush=True)
            time.sleep(min(30, 2 ** attempt))


def daily_tasks(dataset, start, end):
    day = start
    while day <= end:
        value = day.isoformat()
        if dataset == 'B1610':
            params = dict(settlementDateFrom=value, settlementDateTo=value,
                          settlementPeriodFrom=1, settlementPeriodTo=50)
        else:
            params = {'from': value, 'to': value,
                      'settlementPeriodFrom': 1, 'settlementPeriodTo': 50}
        yield (f'raw/elexon/{dataset.lower()}/{day.year}/{value}.json.gz',
               API + f'datasets/{dataset}/stream', params, (value, value))
        day += dt.timedelta(days=1)


def monthly_tasks(dataset, start, end):
    day = start
    while day <= end:
        last = min(end, dt.date(day.year, day.month, calendar.monthrange(day.year, day.month)[1]))
        params = dict(settlementDateFrom=day.isoformat(), settlementDateTo=last.isoformat())
        yield (f'raw/elexon/{dataset.lower()}/{day:%Y-%m}.json.gz',
               API + f'datasets/{dataset}/stream', params, (day.isoformat(), last.isoformat()))
        day = last + dt.timedelta(days=1)


def run(tasks, workers):
    tasks = list(tasks)
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        jobs = {pool.submit(download, *task): task[0] for task in tasks}
        for i, future in enumerate(concurrent.futures.as_completed(jobs), 1):
            try:
                result = future.result()
                print(f'{i}/{len(tasks)} OK {result["path"]} rows={result.get("rows", "-")} bytes={result["bytes"]}', flush=True)
            except Exception as exc:
                failures.append({'path': jobs[future], 'error': str(exc)})
                print(f'{i}/{len(tasks)} FAILED {jobs[future]} {exc}', flush=True)
    if failures:
        raise RuntimeError(json.dumps(failures))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dataset', choices=['B1610', 'MELS', 'MILS', 'FUELHH'], required=True)
    parser.add_argument('--start', default='2023-01-01', type=dt.date.fromisoformat)
    parser.add_argument('--end', default='2025-12-31', type=dt.date.fromisoformat)
    parser.add_argument('--workers', default=8, type=int)
    args = parser.parse_args()
    factory = monthly_tasks if args.dataset == 'FUELHH' else daily_tasks
    run(factory(args.dataset, args.start, args.end), args.workers)
