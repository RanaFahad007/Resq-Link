"""Estimates blood demand by group for the next period.

Reads JSON on standard input and writes JSON on standard output:
  in:  {"horizon": 14, "minHistory": 56, "series": {"A+": [units per day, oldest first], ...}}
  out: {"groups": {"A+": {"status": "ok", "forecast": 12, "mae": 2.1, "baselineMae": 3.0, ...}}}

Method: a weighted average of daily demand in which recent days count more.
The weighting is chosen on the earlier part of the history and judged on the
later part (requirement N07). The baseline repeats the previous period.
Standard library only.
"""

import json
import sys

HALF_LIVES = (7, 14, 28, 56, 112)


def weighted_total(history, half_life, horizon):
    weight_sum = value_sum = 0.0
    for age, units in enumerate(reversed(history)):
        weight = 0.5 ** (age / half_life)
        weight_sum += weight
        value_sum += weight * units
    return horizon * value_sum / weight_sum


def errors(series, start, end, horizon, predict):
    """Absolute error of each period total, predicting only from earlier days."""
    found = []
    for origin in range(start, end - horizon + 1, 7):
        actual = sum(series[origin:origin + horizon])
        found.append(abs(predict(series[:origin]) - actual))
    return found


def mean(values):
    return sum(values) / len(values)


def forecast_group(series, horizon, min_history):
    if len(series) < min_history or sum(series) == 0:
        return {"status": "insufficient_history", "days": len(series)}

    # Tune on the earlier period and evaluate on the later one, without overlap.
    split = len(series) - max(2 * horizon, len(series) // 3)
    first = max(horizon, split // 3)

    def tuning_error(half_life):
        return mean(errors(series, first, split, horizon,
                           lambda h: weighted_total(h, half_life, horizon)))

    best = min(HALF_LIVES, key=tuning_error)
    model = errors(series, split, len(series), horizon,
                   lambda h: weighted_total(h, best, horizon))
    baseline = errors(series, split, len(series), horizon,
                      lambda h: sum(h[-horizon:]))
    return {
        "status": "ok",
        "forecast": round(weighted_total(series, best, horizon)),
        "mae": round(mean(model), 2),
        "baselineMae": round(mean(baseline), 2),
        "halfLifeDays": best,
        "evaluatedPeriods": len(model),
        "days": len(series),
    }


def main():
    request = json.load(sys.stdin)
    horizon = int(request["horizon"])
    groups = {
        group: forecast_group([float(v) for v in series], horizon, int(request["minHistory"]))
        for group, series in request["series"].items()
    }
    json.dump({"groups": groups}, sys.stdout)


if __name__ == "__main__":
    main()
