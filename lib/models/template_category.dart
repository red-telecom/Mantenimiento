import 'package:flutter/material.dart';

/// Template categories for organizing document templates.
/// Each category groups related template types together.
enum TemplateCategory {
  customerOrder,
  customerInvoice,
  vendorOrder,
  vendorBill,
}

extension TemplateCategoryExtension on TemplateCategory {
  /// Display name for the category
  String get displayName {
    switch (this) {
      case TemplateCategory.customerOrder:
        return 'Pedido de cliente';
      case TemplateCategory.customerInvoice:
        return 'Factura de cliente';
      case TemplateCategory.vendorOrder:
        return 'Pedido a contrata';
      case TemplateCategory.vendorBill:
        return 'Factura de contrata';
    }
  }

  /// Description explaining the purpose of this category
  String get description {
    switch (this) {
      case TemplateCategory.customerOrder:
        return 'Establece un contrato entre tú y el cliente con el alcance del trabajo y el precio.';
      case TemplateCategory.customerInvoice:
        return 'Cobra el pago al cliente.';
      case TemplateCategory.vendorOrder:
        return 'Crea un compromiso de coste.';
      case TemplateCategory.vendorBill:
        return 'Registra una factura de una contrata.';
    }
  }

  /// Color associated with this category
  Color get color {
    switch (this) {
      case TemplateCategory.customerOrder:
        return const Color(0xFFE67E22); // Orange
      case TemplateCategory.customerInvoice:
        return const Color(0xFF3498DB); // Blue
      case TemplateCategory.vendorOrder:
        return const Color(0xFF27AE60); // Green
      case TemplateCategory.vendorBill:
        return const Color(0xFF9B59B6); // Purple
    }
  }

  /// Icon for the category
  IconData get icon {
    switch (this) {
      case TemplateCategory.customerOrder:
        return Icons.assignment;
      case TemplateCategory.customerInvoice:
        return Icons.receipt_long;
      case TemplateCategory.vendorOrder:
        return Icons.shopping_cart;
      case TemplateCategory.vendorBill:
        return Icons.receipt;
    }
  }
}
