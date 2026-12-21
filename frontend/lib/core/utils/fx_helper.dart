/// Lightweight client-side FX conversion helper matching backend `fx_utils.py`
/// fallback rates for screens that aggregate mixed-currency documents locally.
class FxHelper {
  static const Map<String, double> defaultUsdRates = {
    'USD': 1.0,
    'INR': 84.50,
    'QAR': 3.64,
    'AED': 3.6725,
    'SAR': 3.75,
    'OMR': 0.385,
    'KWD': 0.307,
    'BHD': 0.376,
    'EUR': 0.94,
    'GBP': 0.79,
  };

  static double convert(double amount, String fromCurrency, String toCurrency) {
    final src = fromCurrency.trim().toUpperCase();
    final dst = toCurrency.trim().toUpperCase();
    if (src == dst || amount == 0.0) return amount;
    final srcRate = defaultUsdRates[src] ?? 0.0;
    final dstRate = defaultUsdRates[dst] ?? 0.0;
    if (srcRate <= 0 || dstRate <= 0) return amount;
    return (amount / srcRate) * dstRate;
  }

  static double sumConverted<T>(
    Iterable<T> items,
    String targetCurrency, {
    required String Function(T item) currencyOf,
    required double Function(T item) amountOf,
  }) {
    final dst = targetCurrency.trim().isEmpty ? 'INR' : targetCurrency.trim().toUpperCase();
    var total = 0.0;
    for (final item in items) {
      total += convert(amountOf(item), currencyOf(item), dst);
    }
    return total;
  }
}
