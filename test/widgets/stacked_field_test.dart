import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';

void main() {
  testWidgets('la etiqueta da nombre al campo y no oculta sus botones',
      (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StackedField(
          label: 'Contraseña',
          child: TextField(
            decoration: InputDecoration(
              suffixIcon: IconButton(
                  tooltip: 'Mostrar', icon: const Icon(Icons.visibility), onPressed: () {}),
            ),
          ),
        ),
      ),
    ));
    expect(tester.getSemantics(find.byType(EditableText)),
        containsSemantics(label: 'Contraseña', isTextField: true));
    expect(tester.getSemantics(find.byType(IconButton)),
        containsSemantics(tooltip: 'Mostrar', isButton: true));
    semantica.dispose();
  });
}
