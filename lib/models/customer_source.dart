import 'package:flutter/material.dart';

enum CustomerSource {
  referral,
  google,
  facebook,
  instagram,
  website,
  walkIn,
  billboard,
  linkedin,
  yardSign,
  email,
  phone,
  other;

  String get displayName {
    switch (this) {
      case CustomerSource.referral:
        return 'Recomendación';
      case CustomerSource.google:
        return 'Búsqueda en Google';
      case CustomerSource.facebook:
        return 'Facebook';
      case CustomerSource.instagram:
        return 'Instagram';
      case CustomerSource.website:
        return 'Sitio web';
      case CustomerSource.walkIn:
        return 'Visita a la oficina';
      case CustomerSource.billboard:
        return 'Valla publicitaria';
      case CustomerSource.linkedin:
        return 'LinkedIn';
      case CustomerSource.yardSign:
        return 'Cartel en obra';
      case CustomerSource.email:
        return 'Campaña de correo';
      case CustomerSource.phone:
        return 'Llamada telefónica';
      case CustomerSource.other:
        return 'Otros';
    }
  }

  String get description {
    switch (this) {
      case CustomerSource.referral:
        return 'Recomendado por un cliente o contacto';
      case CustomerSource.google:
        return 'Encontrado mediante búsqueda en Google';
      case CustomerSource.facebook:
        return 'Redes sociales: Facebook';
      case CustomerSource.instagram:
        return 'Redes sociales: Instagram';
      case CustomerSource.website:
        return 'Consulta directa desde la web';
      case CustomerSource.walkIn:
        return 'Acudió a la oficina';
      case CustomerSource.billboard:
        return 'Vio una valla publicitaria';
      case CustomerSource.linkedin:
        return 'Redes sociales: LinkedIn';
      case CustomerSource.yardSign:
        return 'Vio un cartel en obra';
      case CustomerSource.email:
        return 'Campaña de marketing por correo';
      case CustomerSource.phone:
        return 'Llamada entrante';
      case CustomerSource.other:
        return 'Otro origen';
    }
  }

  IconData get icon {
    switch (this) {
      case CustomerSource.referral:
        return Icons.people;
      case CustomerSource.google:
        return Icons.search;
      case CustomerSource.facebook:
        return Icons.facebook;
      case CustomerSource.instagram:
        return Icons.camera_alt;
      case CustomerSource.website:
        return Icons.language;
      case CustomerSource.walkIn:
        return Icons.store;
      case CustomerSource.billboard:
        return Icons.signpost;
      case CustomerSource.linkedin:
        return Icons.business;
      case CustomerSource.yardSign:
        return Icons.sign_language;
      case CustomerSource.email:
        return Icons.email;
      case CustomerSource.phone:
        return Icons.phone;
      case CustomerSource.other:
        return Icons.more_horiz;
    }
  }

  bool get requiresReferrerName {
    return this == CustomerSource.referral;
  }

  /// Convert to database value (snake_case)
  String toDbValue() {
    switch (this) {
      case CustomerSource.walkIn:
        return 'walk_in';
      case CustomerSource.yardSign:
        return 'yard_sign';
      default:
        return name;
    }
  }

  static CustomerSource fromString(String source) {
    switch (source.toLowerCase()) {
      case 'referral':
        return CustomerSource.referral;
      case 'google':
        return CustomerSource.google;
      case 'facebook':
        return CustomerSource.facebook;
      case 'instagram':
        return CustomerSource.instagram;
      case 'website':
        return CustomerSource.website;
      case 'walkin':
      case 'walk_in':
        return CustomerSource.walkIn;
      case 'billboard':
        return CustomerSource.billboard;
      case 'linkedin':
        return CustomerSource.linkedin;
      case 'yard_sign':
      case 'yardsign':
      case 'yardSign':
        return CustomerSource.yardSign;
      case 'email':
        return CustomerSource.email;
      case 'phone':
        return CustomerSource.phone;
      case 'other':
        return CustomerSource.other;
      default:
        return CustomerSource.other;
    }
  }
}
