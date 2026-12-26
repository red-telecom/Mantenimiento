import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Piezas del panel de mando. Los colores de serie están comprobados para daltonismo; los de estado van siempre con icono o texto.
const colorEntradas = AppColors.primaryLight, colorRestablecidas = AppColors.invoiceAccent;

/// Tarjeta del panel, con su título y, si hace falta, algo a la derecha.
class Tarjeta extends StatelessWidget {
  const Tarjeta(
      {super.key,
      required this.titulo,
      required this.child,
      this.extra,
      this.alPulsar,
      this.elegida = false});

  final String titulo;
  final Widget child;
  final Widget? extra;
  final VoidCallback? alPulsar;
  final bool elegida;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
              color: elegida ? tema.colorScheme.primary : tema.colorScheme.onSurface.withValues(alpha: 0.12),
              width: elegida ? 2 : 1)),
      child: InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.base),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(titulo, style: tema.textTheme.titleSmall)),
              if (extra != null) extra!,
            ]),
            const SizedBox(height: AppSpacing.sm),
            child,
          ]),
        ),
      ),
    );
  }
}

/// Diferencia con el periodo anterior. [mejora] dice si el cambio es bueno; nulo, si no hay cambio.
class Diferencia extends StatelessWidget {
  const Diferencia(this.texto, {super.key, this.sube, this.mejora});

  final String texto;
  final bool? sube, mejora;

  @override
  Widget build(BuildContext context) => Row(children: [
        if (sube != null)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: Icon(sube! ? Icons.arrow_upward : Icons.arrow_downward,
                size: 16,
                color: mejora == null
                    ? AppColors.textTertiary
                    : mejora!
                        ? AppColors.success
                        : AppColors.error),
          ),
        Expanded(
            child: Text(texto, style: Theme.of(context).textTheme.bodySmall)),
      ]);
}

/// Cifra grande de un contador.
class Cifra extends StatelessWidget {
  const Cifra(this.texto, {super.key, this.alerta = false});

  final String texto;
  final bool alerta;

  @override
  Widget build(BuildContext context) => Row(children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(texto,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700, height: 1.1)),
          ),
        ),
        if (alerta)
          const Padding(
              padding: EdgeInsets.only(left: AppSpacing.sm),
              child: Icon(Icons.error_outline, color: AppColors.error)),
      ]);
}

/// Línea de tendencia sin ejes: acompaña a una cifra que ya dice el valor.
class Tendencia extends StatelessWidget {
  const Tendencia(this.valores, {super.key});

  final List<int> valores;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 40,
          width: double.infinity,
          child: CustomPaint(painter: _Linea(valores)),
        ),
      );
}

class _Linea extends CustomPainter {
  _Linea(this.valores);

  final List<int> valores;

  @override
  void paint(Canvas canvas, Size size) {
    if (valores.length < 2) return;
    final tope = math.max(1, valores.reduce(math.max));
    Offset punto(int i) => Offset(4 + (size.width - 8) * i / (valores.length - 1),
        size.height - 4 - (size.height - 8) * valores[i] / tope);
    final linea = Path()..moveTo(punto(0).dx, punto(0).dy);
    for (var i = 1; i < valores.length; i++) {
      linea.lineTo(punto(i).dx, punto(i).dy);
    }
    canvas.drawPath(
        Path.from(linea)
          ..lineTo(size.width - 4, size.height)
          ..lineTo(4, size.height)
          ..close(),
        Paint()..color = colorEntradas.withValues(alpha: .12));
    canvas.drawPath(
        linea,
        Paint()
          ..color = colorEntradas
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(
        punto(valores.length - 1), 4, Paint()..color = colorEntradas);
  }

  @override
  bool shouldRepaint(_Linea antes) => antes.valores != valores;
}

/// Medidor de una proporción, de 0 a 1. Sin valor, solo la pista.
class Medidor extends StatelessWidget {
  const Medidor(this.valor, {super.key, required this.centro});

  final double? valor;
  final String centro;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 104,
        width: double.infinity,
        child: CustomPaint(
          painter: _Arco(valor),
          child: Align(
              alignment: const Alignment(0, .75),
              child: Text(centro,
                  style: Theme.of(context)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700))),
        ),
      );
}

class _Arco extends CustomPainter {
  _Arco(this.valor);

  final double? valor;

  @override
  void paint(Canvas canvas, Size size) {
    final radio = math.min(size.width / 2 - 8, size.height - 16);
    final sitio = Rect.fromCircle(
        center: Offset(size.width / 2, size.height - 6), radius: radio);
    final trazo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(sitio, math.pi, math.pi, false,
        trazo..color = colorEntradas.withValues(alpha: .16));
    if (valor != null && valor! > 0) {
      canvas.drawArc(sitio, math.pi, math.pi * valor!.clamp(0, 1), false,
          trazo..color = colorEntradas);
    }
  }

  @override
  bool shouldRepaint(_Arco antes) => antes.valor != valor;
}

/// Tope del eje: cuatro divisiones de un número redondo.
int topeEje(int maximo) {
  for (var decena = 1;; decena *= 10) {
    for (final paso in [decena, 2 * decena, 5 * decena]) {
      if (paso * 4 >= maximo) return paso * 4;
    }
  }
}

/// Un tramo de la gráfica de columnas.
typedef Periodo = ({String eje, String nombre, int entradas, int restablecidas, int pendientes});

/// Entradas y restablecidas de cada tramo, una junto a la otra. Al pasar por encima dice las cifras.
class Columnas extends StatelessWidget {
  const Columnas(this.tramos, {super.key});

  final List<Periodo> tramos;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    const alto = 180.0;
    final tope = topeEje(tramos.fold(
        0, (m, t) => math.max(m, math.max(t.entradas, t.restablecidas))));
    Widget columna(int valor, Color color) => Flexible(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 14),
            height: alto * valor / tope,
            decoration: BoxDecoration(
                color: color,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(3))),
          ),
        );
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 32,
          height: alto + 16,
          child: ExcludeSemantics(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final v in [tope, tope ~/ 2, 0])
                    SizedBox(
                        height: 16,
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                Text('$v', style: tema.textTheme.bodySmall))),
                ]),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: SizedBox(
              height: alto,
              child: Stack(children: [
                for (final y in const [-1.0, 0.0, 1.0])
                  Align(
                      alignment: Alignment(0, y),
                      child: Divider(height: 1, color: tema.colorScheme.onSurface.withValues(alpha: 0.12))),
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final t in tramos)
                    Expanded(
                      child: Tooltip(
                        message:
                            '${t.nombre}\nEntradas: ${t.entradas}\nRestablecidas: ${t.restablecidas}\nPendientes al terminar: ${t.pendientes}',
                        triggerMode: TooltipTriggerMode.tap,
                        child: ColoredBox(
                          // Toda la franja responde, no solo la columna.
                          color: Colors.transparent,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                columna(t.entradas, colorEntradas),
                                const SizedBox(width: 2),
                                columna(t.restablecidas, colorRestablecidas),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.only(left: 32),
        child: ExcludeSemantics(
          child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final t in {
                  tramos.first,
                  tramos[tramos.length ~/ 2],
                  tramos.last
                })
                  Text(t.eje, style: tema.textTheme.bodySmall),
              ]),
        ),
      ),
    ]);
  }
}

/// Muestra de color con su nombre.
class Leyenda extends StatelessWidget {
  const Leyenda(this.series, {super.key});

  final Map<String, Color> series;

  @override
  Widget build(BuildContext context) => Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          children: [
            for (final s in series.entries)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: s.value, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: AppSpacing.xs),
                Text(s.key, style: Theme.of(context).textTheme.bodySmall),
              ]),
          ]);
}

/// Fila de barras horizontales: nombre, cifra y barra proporcional a [tope]. Con dos partes, la segunda va detrás en su color.
class Barra extends StatelessWidget {
  const Barra(
      {super.key,
      required this.nombre,
      required this.cifra,
      required this.partes,
      required this.tope,
      this.icono,
      this.colorIcono,
      this.detalle,
      this.alPulsar,
      this.elegida});

  final String nombre, cifra;
  final List<(num, Color)> partes;
  final num tope;
  final IconData? icono;
  final Color? colorIcono;
  final String? detalle;
  final VoidCallback? alPulsar;

  /// Si la barra filtra: si está puesta.
  final bool? elegida;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final total = partes.fold<num>(0, (a, p) => a + p.$1);
    final resto = math.max(0, tope - total);
    int parte(num n) => (n * 1000 / math.max(tope, total)).round();
    return Semantics(
      button: alPulsar != null,
      selected: elegida,
      child: InkWell(
        onTap: alPulsar,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Ink(
          decoration: BoxDecoration(
              color: elegida == true ? tema.colorScheme.secondaryContainer : null,
              borderRadius: BorderRadius.circular(AppRadius.sm)),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs, vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (icono != null)
                Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: Icon(icono,
                        size: 18, color: colorIcono ?? AppColors.textTertiary)),
              // En tarjetas estrechas la cifra baja de línea en vez de partir palabras.
              Expanded(
                child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.sm,
                    children: [
                      Text(nombre),
                      Text(cifra,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
              ),
            ]),
            const SizedBox(height: AppSpacing.xs),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 8,
                  color: colorEntradas.withValues(alpha: .12),
                  child: total <= 0
                      ? null
                      : Row(children: [
                          for (final (i, p) in [
                            for (final p in partes)
                              if (p.$1 > 0) p
                          ].indexed) ...[
                            if (i > 0) const SizedBox(width: 2),
                            Expanded(
                                flex: math.max(1, parte(p.$1)),
                                child: ColoredBox(
                                    color: p.$2,
                                    child: const SizedBox.expand())),
                          ],
                          if (parte(resto) > 0) Spacer(flex: parte(resto)),
                        ]),
                ),
              ),
            ),
            if (detalle != null)
              Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(detalle!, style: tema.textTheme.bodySmall)),
          ]),
        ),
      ),
    );
  }
}
