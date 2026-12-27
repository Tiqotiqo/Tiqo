import '../../app/lang.dart';

const _packs = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper';

class VoiceFile {
  const VoiceFile(this.url, this.size, this.sha256);
  final String url, sha256;
  final int size;
}

class Speaker {
  const Speaker(this.id, this.label);
  final int id;
  final String label;
}

class VoiceOffer {
  const VoiceOffer({required this.id, required this.lang, required this.place, required this.model, this.config, required this.licence, required this.credit, required this.speakers});
  final String id, lang, place, licence;

  final String credit;

  final VoiceFile model;
  final VoiceFile? config;
  final List<Speaker> speakers;
  int get size => model.size + (config?.size ?? 0);
}

List<VoiceOffer> get voiceOffers => [
  VoiceOffer(
    id: 'sharvard',
    lang: 'es',
    place: tr('Spain', 'España'),
    model: const VoiceFile('$_packs-es_ES-sharvard-medium-int8.tar.bz2', 23477120, 'bf5507cbdedea650365bd6175b3164a8ecca5847533ddf97afcba9d76ea599d1'),
    licence: 'CC BY 3.0',
    credit: 'Sharvard Corpus, University of Edinburgh',
    speakers: [Speaker(1, tr('Woman', 'Mujer')), Speaker(0, tr('Man', 'Hombre'))],
  ),
  VoiceOffer(
    id: 'kristin',
    lang: 'en',
    place: tr('United States', 'Estados Unidos'),
    model: const VoiceFile('$_packs-en_US-kristin-medium-int8.tar.bz2', 20882061, '16289d7ee8e6b2311a0a0af6531a55f498f82499644a1bb6fddb991fe6fa950c'),
    licence: tr('public domain', 'dominio público'),
    credit: 'LibriVox',
    speakers: [Speaker(0, tr('Woman', 'Mujer'))],
  ),
  VoiceOffer(
    id: 'norman',
    lang: 'en',
    place: tr('United States', 'Estados Unidos'),
    model: const VoiceFile('$_packs-en_US-norman-medium-int8.tar.bz2', 20987233, 'cb481a514bc213ccf3899391c0f27fdcc4e4b814ec30496f28089a027b5aa01b'),
    licence: tr('public domain', 'dominio público'),
    credit: 'LibriVox',
    speakers: [Speaker(0, tr('Man', 'Hombre'))],
  ),
];

const speechData = VoiceFile('https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/espeak-ng-data.tar.bz2', 7252012, '4135ccf82e1f40613491c0874d4945ae9e9c7840933d8e25a6f9e003d9ebf533');
