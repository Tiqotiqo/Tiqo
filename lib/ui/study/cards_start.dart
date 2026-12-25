part of 'study_view.dart';

class _CardsIntro extends StatelessWidget {
  const _CardsIntro({required this.composer, required this.question, required this.answer, required this.color, required this.narrow});
  final Widget composer;
  final TextEditingController question;
  final TextEditingController? answer;
  final Color color;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Make your first card', 'Haz tu primera tarjeta'), style: TextStyle(fontSize: Fs.x2, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.text)),
      const SizedBox(height: Sp.sm),
      Text(
        tr('A question on the front, the answer on the back. You try to remember it, turn it over, and Tiqo brings it back just before you would forget.', 'Delante, una pregunta. Detrás, la respuesta. Intentas recordarla, le das la vuelta y Tiqo te la trae otra vez justo antes de que la olvides.'),
        style: TextStyle(fontSize: Fs.md, height: 1.5, fontWeight: FontWeight.w500, color: C.muted),
      ),
    ]);
    final pair = _CardPair(question: question, answer: answer, color: color);
    if (narrow) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.lg), pair, const SizedBox(height: Sp.lg), composer]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: text), const SizedBox(height: Sp.xl), composer])),
      const SizedBox(width: Sp.x2),
      SizedBox(width: 330, child: pair),
    ]);
  }
}

class _CardPair extends StatelessWidget {
  const _CardPair({required this.question, required this.answer, required this.color});
  final TextEditingController question;
  final TextEditingController? answer;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final paper = Paper.watch(context);
    return ListenableBuilder(
      listenable: Listenable.merge([question, ?answer]),
      builder: (context, _) {
        final gap = answer == null;
        final typed = question.text.trim();
        final shown = [for (final m in gapMark.allMatches(typed)) m[1]!.trim()];
        final q = gap ? typed.replaceAll(gapMark, '____') : typed;
        final a = gap ? shown.join(', ') : answer!.text.trim();
        final (eq, ea) = gap ? (tr('Water boils at ____ °C', 'El agua hierve a ____ °C'), '100') : (tr('What is speed?', '¿Qué es la velocidad?'), tr('Distance over time', 'Espacio entre tiempo'));
        Widget side(String label, String text, String example) => PaperSheet(
              paper: paper,
              cell: 16,
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm + 2, Sp.md, Sp.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(label, style: TextStyle(fontSize: Fs.xxs, height: 1.2, fontWeight: FontWeight.w600, color: paper.soft)),
                Expanded(
                  child: Center(
                    child: Text(text.isEmpty ? example : text, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, height: 1.3, fontWeight: FontWeight.w600, color: text.isEmpty ? paper.soft : paper.ink)),
                  ),
                ),
              ]),
            );
        return ExcludeSemantics(
          child: SizedBox(
            height: 236,
            child: LayoutBuilder(builder: (_, b) {
              final w = min(b.maxWidth * .68, 226.0);
              return Center(
                child: SizedBox(
                  width: min(b.maxWidth, 340),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned(right: 4, bottom: 6, width: w, height: 126, child: Transform.rotate(angle: .035, child: side(tr('Back', 'Detrás'), a, ea))),
                    Positioned(left: 4, top: 6, width: w, height: 126, child: Transform.rotate(angle: -.025, child: side(tr('Front', 'Delante'), q, eq))),
                  ]),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

Future<List<PastedCard>?> _pasteCards(BuildContext context, Subject s, {String? text, Note? from}) => showSqDialog<List<PastedCard>>(context, width: 560, builder: (_) => _PasteCards(s: s, text: text ?? '', from: from));

class _PasteCards extends StatefulWidget {
  const _PasteCards({required this.s, required this.text, this.from});
  final Subject s;
  final String text;
  final Note? from;

  @override
  State<_PasteCards> createState() => _PasteCardsState();
}

class _PasteCardsState extends State<_PasteCards> {
  late final _c = TextEditingController(text: widget.text)..addListener(() => setState(() {}));
  final _off = <String>{};

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = pastedCards(_c.text), on = [for (final c in all) if (!_off.contains(c.question)) c];
    final from = widget.from;
    final name = from == null ? '' : (from.title.isEmpty ? tr('Untitled', 'Sin título') : from.title);
    final intro = from == null
        ? tr('One card per line. Separate question and answer with ::, a tab, = or a dash.', 'Una tarjeta por línea. Separa pregunta y respuesta con ::, un tabulador, = o un guion.')
        : widget.text.isEmpty
            ? tr('"$name" has no lines that look like a question and its answer. Write them here, one per line: question :: answer.', 'En «$name» no hay líneas que parezcan una pregunta con su respuesta. Escríbelas aquí, una por línea: pregunta :: respuesta.')
            : tr('This is what "$name" has that looks like a card. Change it or untick what you don\'t want.', 'Esto es lo que en «$name» parece una tarjeta. Cámbialo o quita lo que no quieras.');
    final c = pigment(Color(widget.s.color));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .86),
      child: Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(from == null ? tr('Paste several cards', 'Pegar varias tarjetas') : tr('Cards from a note', 'Tarjetas de una nota'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
          const SizedBox(height: Sp.xs),
          Text(intro, style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted)),
          const SizedBox(height: Sp.lg),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 110, maxHeight: 180),
            child: Field(controller: _c, maxLines: null, autofocus: !touchUI(context), hint: tr('Mitosis :: Division of a cell\nOsmosis = Water crossing a membrane', 'Mitosis :: División de una célula\nÓsmosis = Paso de agua por una membrana')),
          ),
          if (all.isNotEmpty) ...[
            const SizedBox(height: Sp.md),
            Flexible(
              child: EdgeFade(
                top: 20,
                bottom: 28,
                child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                  for (final x in all)
                    Hover(
                      onTap: () => setState(() => _off.contains(x.question) ? _off.remove(x.question) : _off.add(x.question)),
                      r: R.md,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
                      builder: (_) {
                        final yes = !_off.contains(x.question);
                        return AnimatedOpacity(
                          duration: Mo.fast,
                          opacity: yes ? 1 : .45,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(yes ? IcF.squareCheck : Ic.square, size: 18, color: yes ? C.ink(c) : C.faint)),
                            const SizedBox(width: Sp.md),
                            Expanded(child: Text(x.question, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w600, color: C.text))),
                            const SizedBox(width: Sp.md),
                            Expanded(child: Text(x.answer, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.muted))),
                          ]),
                        );
                      },
                    ),
                ]),
              ),
            ),
          ] else if (_c.text.trim().isNotEmpty) ...[
            const SizedBox(height: Sp.md),
            Text(tr('I don\'t see any question with its answer yet.', 'Aún no veo ninguna pregunta con su respuesta.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
          ],
          const SizedBox(height: Sp.xl),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Btn(tr('Cancel', 'Cancelar'), ghost: true, pill: true, onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: Sp.sm),
            Btn(on.length == 1 ? tr('Add 1 card', 'Añadir 1 tarjeta') : (on.isEmpty ? tr('Add cards', 'Añadir tarjetas') : tr('Add ${on.length} cards', 'Añadir ${on.length} tarjetas')), primary: true, pill: true, onTap: on.isEmpty ? null : () => Navigator.of(context).pop(on)),
          ]),
        ]),
      ),
    );
  }
}
