/// List of countries for dropdown selection
class CountryList {
  /// Get list of countries con España y sus vecinos al principio
  static List<CountryOption> getCountries() {
    return [
      CountryOption(name: 'España', code: 'ES'),
      CountryOption(name: 'Portugal', code: 'PT'),
      CountryOption(name: 'Francia', code: 'FR'),
      CountryOption(name: '───────────────', code: '', isEnabled: false),
      CountryOption(name: 'Afganistán', code: 'AF'),
      CountryOption(name: 'Albania', code: 'AL'),
      CountryOption(name: 'Alemania', code: 'DE'),
      CountryOption(name: 'Arabia Saudí', code: 'SA'),
      CountryOption(name: 'Argelia', code: 'DZ'),
      CountryOption(name: 'Argentina', code: 'AR'),
      CountryOption(name: 'Australia', code: 'AU'),
      CountryOption(name: 'Austria', code: 'AT'),
      CountryOption(name: 'Bélgica', code: 'BE'),
      CountryOption(name: 'Brasil', code: 'BR'),
      CountryOption(name: 'Bulgaria', code: 'BG'),
      CountryOption(name: 'Canadá', code: 'CA'),
      CountryOption(name: 'Chequia', code: 'CZ'),
      CountryOption(name: 'Chile', code: 'CL'),
      CountryOption(name: 'China', code: 'CN'),
      CountryOption(name: 'Colombia', code: 'CO'),
      CountryOption(name: 'Corea del Sur', code: 'KR'),
      CountryOption(name: 'Croacia', code: 'HR'),
      CountryOption(name: 'Dinamarca', code: 'DK'),
      CountryOption(name: 'Egipto', code: 'EG'),
      CountryOption(name: 'Emiratos Árabes Unidos', code: 'AE'),
      CountryOption(name: 'Estados Unidos', code: 'US'),
      CountryOption(name: 'Filipinas', code: 'PH'),
      CountryOption(name: 'Finlandia', code: 'FI'),
      CountryOption(name: 'Grecia', code: 'GR'),
      CountryOption(name: 'Hong Kong', code: 'HK'),
      CountryOption(name: 'Hungría', code: 'HU'),
      CountryOption(name: 'India', code: 'IN'),
      CountryOption(name: 'Indonesia', code: 'ID'),
      CountryOption(name: 'Irlanda', code: 'IE'),
      CountryOption(name: 'Islandia', code: 'IS'),
      CountryOption(name: 'Israel', code: 'IL'),
      CountryOption(name: 'Italia', code: 'IT'),
      CountryOption(name: 'Japón', code: 'JP'),
      CountryOption(name: 'Malasia', code: 'MY'),
      CountryOption(name: 'México', code: 'MX'),
      CountryOption(name: 'Noruega', code: 'NO'),
      CountryOption(name: 'Nueva Zelanda', code: 'NZ'),
      CountryOption(name: 'Países Bajos', code: 'NL'),
      CountryOption(name: 'Pakistán', code: 'PK'),
      CountryOption(name: 'Polonia', code: 'PL'),
      CountryOption(name: 'Reino Unido', code: 'GB'),
      CountryOption(name: 'Rumanía', code: 'RO'),
      CountryOption(name: 'Rusia', code: 'RU'),
      CountryOption(name: 'Singapur', code: 'SG'),
      CountryOption(name: 'Sudáfrica', code: 'ZA'),
      CountryOption(name: 'Suecia', code: 'SE'),
      CountryOption(name: 'Suiza', code: 'CH'),
      CountryOption(name: 'Tailandia', code: 'TH'),
      CountryOption(name: 'Taiwán', code: 'TW'),
      CountryOption(name: 'Turquía', code: 'TR'),
      CountryOption(name: 'Ucrania', code: 'UA'),
      CountryOption(name: 'Vietnam', code: 'VN'),
    ];
  }

  /// Find a country ISO code by its name (p. ej. 'España' → 'ES')
  static String? findCountryCodeByName(String name) {
    final lowerName = name.toLowerCase();
    for (final country in getCountries()) {
      if (country.isEnabled && country.name.toLowerCase() == lowerName) {
        return country.code;
      }
    }
    return null;
  }

  /// Find a country name by its ISO code (p. ej. 'ES' → 'España')
  static String? findCountryNameByCode(String code) {
    final upperCode = code.toUpperCase();
    for (final country in getCountries()) {
      if (country.code == upperCode && country.isEnabled) {
        return country.name;
      }
    }
    return null;
  }

  /// Get the state/province label based on country
  static String getStateLabel(String? country) => 'Provincia';

  /// Get the postal code label based on country
  static String getPostalCodeLabel(String? country) => 'Código postal';
}

/// Represents a country option in the dropdown
class CountryOption {
  final String name;
  final String code;
  final bool isEnabled;

  CountryOption({
    required this.name,
    required this.code,
    this.isEnabled = true,
  });
}
