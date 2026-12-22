import 'package:intl/intl.dart';

/// Importe en euros con formato español: 1234.5 → «1234,50 €».
String importe(num valor, [int decimales = 2]) => NumberFormat.currency(
  locale: 'es_ES',
  symbol: '€',
  decimalDigits: decimales,
).format(valor);

/// Represents a currency option for dropdown selection
class CurrencyOption {
  final String code;   // ISO 4217 code: USD, CAD, EUR, GBP, AUD
  final String name;   // Full name: "US Dollar", "Canadian Dollar"
  final String symbol; // Currency symbol: $, CA$, £, €, A$

  const CurrencyOption({
    required this.code,
    required this.name,
    required this.symbol,
  });
}

/// Utility class for currency-related operations
class CurrencyUtils {
  /// Get list of supported currencies with priority currencies first
  static List<CurrencyOption> getCurrencies() {
    return const [
      // Priority currencies at the top
      CurrencyOption(code: 'EUR', name: 'Euro', symbol: '€'),
      CurrencyOption(code: 'USD', name: 'Dólar estadounidense', symbol: '\$'),
      CurrencyOption(code: 'CAD', name: 'Dólar canadiense', symbol: '\$'),
      CurrencyOption(code: 'GBP', name: 'Libra esterlina', symbol: '£'),
      CurrencyOption(code: 'AUD', name: 'Dólar australiano', symbol: 'A\$'),

      // Other currencies alphabetically by code
      CurrencyOption(code: 'CHF', name: 'Franco suizo', symbol: 'CHF'),
      CurrencyOption(code: 'CNY', name: 'Yuan chino', symbol: '¥'),
      CurrencyOption(code: 'DKK', name: 'Corona danesa', symbol: 'kr'),
      CurrencyOption(code: 'HKD', name: 'Dólar de Hong Kong', symbol: 'HK\$'),
      CurrencyOption(code: 'INR', name: 'Rupia india', symbol: '₹'),
      CurrencyOption(code: 'JPY', name: 'Yen japonés', symbol: '¥'),
      CurrencyOption(code: 'MXN', name: 'Peso mexicano', symbol: 'MX\$'),
      CurrencyOption(code: 'NOK', name: 'Corona noruega', symbol: 'kr'),
      CurrencyOption(code: 'NZD', name: 'Dólar neozelandés', symbol: 'NZ\$'),
      CurrencyOption(code: 'SEK', name: 'Corona sueca', symbol: 'kr'),
      CurrencyOption(code: 'SGD', name: 'Dólar de Singapur', symbol: 'S\$'),
      CurrencyOption(code: 'ZAR', name: 'Rand sudafricano', symbol: 'R'),
    ];
  }

  /// Get the default currency code for a given country name
  static String getDefaultCurrencyForCountry(String? country) {
    if (country == null || country.isEmpty) {
      return 'EUR';
    }

    // Map country names to currency codes
    const countryToCurrency = {
      // North America
      'Estados Unidos': 'USD',
      'Canadá': 'CAD',
      'México': 'MXN',

      // Europe - GBP
      'Reino Unido': 'GBP',

      // Europe - EUR
      'Alemania': 'EUR',
      'Francia': 'EUR',
      'Italia': 'EUR',
      'España': 'EUR',
      'Países Bajos': 'EUR',
      'Bélgica': 'EUR',
      'Austria': 'EUR',
      'Irlanda': 'EUR',
      'Portugal': 'EUR',
      'Finlandia': 'EUR',
      'Grecia': 'EUR',

      // Europe - Other
      'Suiza': 'CHF',
      'Noruega': 'NOK',
      'Suecia': 'SEK',
      'Dinamarca': 'DKK',
      'Polonia': 'PLN',
      'Chequia': 'CZK',
      'Hungría': 'HUF',
      'Rumanía': 'RON',
      'Bulgaria': 'BGN',
      'Croacia': 'EUR',
      'Islandia': 'ISK',

      // Asia-Pacific
      'Australia': 'AUD',
      'Nueva Zelanda': 'NZD',
      'Japón': 'JPY',
      'China': 'CNY',
      'Hong Kong': 'HKD',
      'Singapur': 'SGD',
      'Corea del Sur': 'KRW',
      'India': 'INR',
      'Tailandia': 'THB',
      'Malasia': 'MYR',
      'Indonesia': 'IDR',
      'Filipinas': 'PHP',
      'Vietnam': 'VND',
      'Taiwán': 'TWD',
      'Pakistán': 'PKR',

      // Middle East
      'Emiratos Árabes Unidos': 'AED',
      'Arabia Saudí': 'SAR',
      'Israel': 'ILS',
      'Turquía': 'TRY',

      // Africa
      'Sudáfrica': 'ZAR',
      'Egipto': 'EGP',

      // South America
      'Brasil': 'BRL',
      'Argentina': 'ARS',
      'Chile': 'CLP',
      'Colombia': 'COP',

      // Other
      'Rusia': 'RUB',
      'Ucrania': 'UAH',
    };

    return countryToCurrency[country] ?? 'EUR';
  }

  /// Get the currency symbol for a given currency code
  static String getSymbol(String currencyCode) {
    final currencies = getCurrencies();
    final currency = currencies.firstWhere(
      (c) => c.code == currencyCode,
      orElse: () => const CurrencyOption(code: 'EUR', name: 'Euro', symbol: '€'),
    );
    return currency.symbol;
  }

  /// Get a CurrencyOption by code
  static CurrencyOption? getCurrencyByCode(String currencyCode) {
    final currencies = getCurrencies();
    try {
      return currencies.firstWhere((c) => c.code == currencyCode);
    } catch (_) {
      return null;
    }
  }

  /// Format a currency amount with the appropriate symbol and formatting
  static String formatCurrency(double amount, String currencyCode) {
    final symbol = getSymbol(currencyCode);

    // Use NumberFormat for proper formatting
    final formatter = NumberFormat.currency(
      symbol: symbol,
      decimalDigits: 2,
    );

    return formatter.format(amount);
  }

  /// Get a NumberFormat instance for the given currency
  static NumberFormat getFormatter(String currencyCode) {
    final symbol = getSymbol(currencyCode);
    return NumberFormat.currency(
      symbol: symbol,
      decimalDigits: 2,
    );
  }

  /// Format currency without decimals (for display of whole numbers)
  static String formatCurrencyCompact(double amount, String currencyCode) {
    final symbol = getSymbol(currencyCode);

    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1).replaceAll('.', ',')} M$symbol';
    } else if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil $symbol';
    }

    return '${amount.toStringAsFixed(0)} $symbol';
  }
}
