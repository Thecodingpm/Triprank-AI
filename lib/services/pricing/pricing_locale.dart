import 'dart:ui';

/// Localized pricing based on device country code.
/// The App Store / Play Store will charge the user in their local currency;
/// this model is purely for display purposes on the paywall screen.
class LocalizedPricing {
  final String currencySymbol;
  final String monthlyPrice;
  final String yearlyPrice;
  final String saveBadge;

  const LocalizedPricing({
    required this.currencySymbol,
    required this.monthlyPrice,
    required this.yearlyPrice,
    required this.saveBadge,
  });

  String get monthly => '$currencySymbol$monthlyPrice';
  String get yearly => '$currencySymbol$yearlyPrice';
}

/// Map of ISO-3166-1 alpha-2 country codes → pricing.
const Map<String, LocalizedPricing> _pricingByCountry = {
  // 🇵🇰 Pakistan
  'PK': LocalizedPricing(
    currencySymbol: 'Rs.',
    monthlyPrice: '399',
    yearlyPrice: '3,499',
    saveBadge: 'SAVE 27%',
  ),
  // 🇮🇳 India
  'IN': LocalizedPricing(
    currencySymbol: '₹',
    monthlyPrice: '399',
    yearlyPrice: '3,499',
    saveBadge: 'SAVE 27%',
  ),
  // 🇦🇺 Australia
  'AU': LocalizedPricing(
    currencySymbol: 'A\$',
    monthlyPrice: '6.99',
    yearlyPrice: '59.99',
    saveBadge: 'SAVE 28%',
  ),
  // 🇺🇸 United States
  'US': LocalizedPricing(
    currencySymbol: '\$',
    monthlyPrice: '4.99',
    yearlyPrice: '39.99',
    saveBadge: 'SAVE 33%',
  ),
  // 🇬🇧 United Kingdom
  'GB': LocalizedPricing(
    currencySymbol: '£',
    monthlyPrice: '3.99',
    yearlyPrice: '32.99',
    saveBadge: 'SAVE 31%',
  ),
  // 🇨🇦 Canada
  'CA': LocalizedPricing(
    currencySymbol: 'C\$',
    monthlyPrice: '6.49',
    yearlyPrice: '54.99',
    saveBadge: 'SAVE 29%',
  ),
  // 🇸🇦 Saudi Arabia
  'SA': LocalizedPricing(
    currencySymbol: 'SAR ',
    monthlyPrice: '18',
    yearlyPrice: '159',
    saveBadge: 'SAVE 26%',
  ),
  // 🇦🇪 UAE
  'AE': LocalizedPricing(
    currencySymbol: 'AED ',
    monthlyPrice: '18',
    yearlyPrice: '159',
    saveBadge: 'SAVE 26%',
  ),
  // 🇩🇪🇫🇷🇮🇹🇪🇸 Euro zone (catch-all set below)
  'DE': LocalizedPricing(
    currencySymbol: '€',
    monthlyPrice: '4.49',
    yearlyPrice: '37.99',
    saveBadge: 'SAVE 29%',
  ),
  'FR': LocalizedPricing(
    currencySymbol: '€',
    monthlyPrice: '4.49',
    yearlyPrice: '37.99',
    saveBadge: 'SAVE 29%',
  ),
  'IT': LocalizedPricing(
    currencySymbol: '€',
    monthlyPrice: '4.49',
    yearlyPrice: '37.99',
    saveBadge: 'SAVE 29%',
  ),
  'ES': LocalizedPricing(
    currencySymbol: '€',
    monthlyPrice: '4.49',
    yearlyPrice: '37.99',
    saveBadge: 'SAVE 29%',
  ),
  // 🇧🇩 Bangladesh
  'BD': LocalizedPricing(
    currencySymbol: '৳',
    monthlyPrice: '550',
    yearlyPrice: '4,799',
    saveBadge: 'SAVE 27%',
  ),
  // 🇳🇬 Nigeria
  'NG': LocalizedPricing(
    currencySymbol: '₦',
    monthlyPrice: '3,999',
    yearlyPrice: '34,999',
    saveBadge: 'SAVE 27%',
  ),
};

/// Default fallback (USD) when the country is not in the map.
const _default = LocalizedPricing(
  currencySymbol: '\$',
  monthlyPrice: '4.99',
  yearlyPrice: '39.99',
  saveBadge: 'SAVE 33%',
);

/// Resolves pricing based on the device's current locale.
LocalizedPricing getLocalizedPricing() {
  final locale = PlatformDispatcher.instance.locale;
  final countryCode = locale.countryCode ?? '';
  return _pricingByCountry[countryCode] ?? _default;
}
