import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../logic/csv_db.dart';
import '../common.dart';
import '../kit.dart' show Hover;

/// Un CSV como tabla: cabecera fija, números a la derecha y orden al tocar una columna.
class CsvSheet extends StatefulWidget {
  const CsvSheet({super.key, required this.rows});
  final List<List<String>> rows;

  @override
  State<CsvSheet> createState() => _CsvSheetState();
}

class _CsvSheetState extends State<CsvSheet> {
  static const _numW = 52.0;
  final _h = ScrollController();
  final _v = ScrollController();
  late final int _cols = widget.rows.fold(0, (a, r) => max(a, r.length));
  late final List<bool> _nums = [
    for (var c = 0; c < _cols; c++)
      () {
        final v = [for (final r in widget.rows.skip(1).take(200)) if (_at(r, c).isNotEmpty) _at(r, c)];
        return v.isNotEmpty && v.every(isCsvNumber);
      }(),
  ];
  late List<int> _order = _plain;
  int? _by;
  bool _asc = true;

  List<int> get _plain => [for (var i = 1; i < widget.rows.length; i++) i];
  String _at(List<String> r, int c) => c < r.length ? r[c].trim() : '';

  @override
  void dispose() {
    _h.dispose();
    _v.dispose();
    super.dispose();
  }

  void _sort(int c) => setState(() {
        if (_by == c && !_asc) {
          _by = null;
          _asc = true;
          _order = _plain;
          return;
        }
        _asc = _by != c;
        _by = c;
        final keys = _nums[c] ? csvNumbers([for (final r in widget.rows) _at(r, c)]) : null;
        _order = _plain
          ..sort((a, b) {
            final x = _at(widget.rows[a], c), y = _at(widget.rows[b], c);
            if (x.isEmpty || y.isEmpty) return x.isEmpty == y.isEmpty ? a.compareTo(b) : (x.isEmpty ? 1 : -1);
            final r = keys != null ? keys[a]!.compareTo(keys[b]!) : x.toLowerCase().compareTo(y.toLowerCase());
            return r == 0 ? a.compareTo(b) : (_asc ? r : -r);
          });
      });

  @override
  Widget build(BuildContext context) {
    final k = MediaQuery.textScalerOf(context).scale(1);
    final widths = [
      for (var c = 0; c < _cols; c++) (widget.rows.take(120).fold<int>(0, (a, r) => max(a, _at(r, c).length)) * 7.6 * k + 40).clamp(84.0, 320.0),
    ];
    return LayoutBuilder(builder: (context, box) {
      final content = widths.fold(_numW, (a, b) => a + b) + Sp.lg;
      final rowH = 34.0 * k;
      return Scrollbar(
        controller: _h,
        child: SingleChildScrollView(
          controller: _h,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: max(content, box.maxWidth),
            child: Column(children: [
              Container(
                height: 40 * k,
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
                child: Row(children: [
                  const SizedBox(width: _numW),
                  for (var c = 0; c < _cols; c++)
                    Semantics(
                      button: true,
                      child: Hover(
                        onTap: () => _sort(c),
                        r: R.xs,
                        padding: EdgeInsets.zero,
                        builder: (h) => SizedBox(
                          width: widths[c],
                          height: 32 * k,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(mainAxisAlignment: _nums[c] ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
                              Flexible(
                                child: Text(_at(widget.rows.first, c).isEmpty ? '${c + 1}' : _at(widget.rows.first, c),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h || _by == c ? C.text : C.muted)),
                              ),
                              if (_by == c) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(_asc ? Ic.chevronUp : Ic.chevronDown, size: 12, color: C.text2)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              Expanded(
                child: SelectionArea(
                  child: ListView.builder(
                    controller: _v,
                    padding: const EdgeInsets.only(bottom: Sp.xl),
                    itemExtent: rowH,
                    itemCount: _order.length,
                    itemBuilder: (_, i) {
                      final r = widget.rows[_order[i]];
                      return DecoratedBox(
                        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                        child: Row(children: [
                          SizedBox(
                            width: _numW,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 14),
                              child: Text('${_order[i]}', maxLines: 1, textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.xs, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                            ),
                          ),
                          for (var c = 0; c < _cols; c++)
                            SizedBox(
                              width: widths[c],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(_at(r, c),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: _nums[c] ? TextAlign.end : TextAlign.start,
                                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: c == 0 ? C.text : C.text2, fontFeatures: const [FontFeature.tabularFigures()])),
                              ),
                            ),
                        ]),
                      );
                    },
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}
