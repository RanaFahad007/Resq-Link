"""Checks for the forecast job. Run: python -m unittest discover forecast"""

import random
import unittest

from forecast import errors, forecast_group, weighted_total


class ForecastTest(unittest.TestCase):
    def test_withholds_forecast_when_history_is_short(self):
        self.assertEqual(forecast_group([1.0] * 55, 14, 56)["status"], "insufficient_history")
        self.assertEqual(forecast_group([0.0] * 90, 14, 56)["status"], "insufficient_history")

    def test_steady_demand_is_predicted_exactly(self):
        result = forecast_group([2.0] * 120, 14, 56)
        self.assertEqual(result["forecast"], 28)
        self.assertEqual(result["mae"], 0)

    def test_minimum_history_still_leaves_periods_to_evaluate(self):
        result = forecast_group([1.0, 3.0] * 28, 14, 56)
        self.assertEqual(result["status"], "ok")
        self.assertGreaterEqual(result["evaluatedPeriods"], 1)

    def test_prediction_never_sees_the_period_it_is_judged_on(self):
        seen = []
        errors(list(range(60)), 30, 60, 14, lambda history: seen.append(len(history)) or 0)
        self.assertEqual(seen, [30, 37, 44])

    def test_beats_repeating_the_last_period_on_noisy_demand(self):
        rng = random.Random(7)
        better = 0
        for _ in range(20):
            series = [float(sum(rng.random() < 0.3 for _ in range(10))) for _ in range(150)]
            result = forecast_group(series, 14, 56)
            better += result["mae"] < result["baselineMae"]
        self.assertGreaterEqual(better, 15)

    def test_recent_days_count_more(self):
        rising = [0.0] * 50 + [4.0] * 14
        self.assertGreater(weighted_total(rising, 7, 14), weighted_total(rising, 112, 14))


if __name__ == "__main__":
    unittest.main()
