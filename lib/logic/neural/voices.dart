import '../../app/lang.dart';

const _piper = 'https://huggingface.co/rhasspy/piper-voices/resolve/97f2183611472245675bc257b5849a85ad0e853e';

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
  const VoiceOffer({required this.id, required this.lang, required this.place, required this.model, required this.config, required this.licence, required this.credit, required this.speakers});
  final String id, lang, place, licence;

  final String credit;
  final VoiceFile model, config;
  final List<Speaker> speakers;
  int get size => model.size + config.size;
}

List<VoiceOffer> get voiceOffers => [
  VoiceOffer(
    id: 'sharvard',
    lang: 'es',
    place: tr('Spain', 'España'),
    model: const VoiceFile('$_piper/es/es_ES/sharvard/medium/es_ES-sharvard-medium.onnx', 76753841, '234dc4cf0fdb53ccb76b9b2c4d7ef1330364762674c1b78c1b62d8608c528a54'),
    config: const VoiceFile('$_piper/es/es_ES/sharvard/medium/es_ES-sharvard-medium.onnx.json', 6160, 'c3d92a576c2fb5ac5120c9feeb6dd09e6577a564e20c75b91981ee1ceb441a90'),
    licence: 'CC BY 3.0',
    credit: 'Sharvard Corpus, University of Edinburgh',
    speakers: [Speaker(1, tr('Woman', 'Mujer')), Speaker(0, tr('Man', 'Hombre'))],
  ),
  VoiceOffer(
    id: 'kristin',
    lang: 'en',
    place: tr('United States', 'Estados Unidos'),
    model: const VoiceFile('$_piper/en/en_US/kristin/medium/en_US-kristin-medium.onnx', 63531379, '5849957f929cbf720c258f8458692d6103fff2f0e3d3b19c8259474bb06a18d4'),
    config: const VoiceFile('$_piper/en/en_US/kristin/medium/en_US-kristin-medium.onnx.json', 4968, '5681426d4aead22195de70531eeeeddb46493cfaffc5764b2ea3db73428b651c'),
    licence: tr('public domain', 'dominio público'),
    credit: 'LibriVox',
    speakers: [Speaker(0, tr('Woman', 'Mujer'))],
  ),
  VoiceOffer(
    id: 'norman',
    lang: 'en',
    place: tr('United States', 'Estados Unidos'),
    model: const VoiceFile('$_piper/en/en_US/norman/medium/en_US-norman-medium.onnx', 63531379, 'b9739443232a80a59c7d18810dd856899bf16a7964725f5ab81ea49b1351cb71'),
    config: const VoiceFile('$_piper/en/en_US/norman/medium/en_US-norman-medium.onnx.json', 4968, '6c2db7f558a4a8deb9fe822583c1c5105f6c4e834dd0f9de8ad17a888ee9fe1d'),
    licence: tr('public domain', 'dominio público'),
    credit: 'LibriVox',
    speakers: [Speaker(0, tr('Man', 'Hombre'))],
  ),
];

const speechData = VoiceFile('https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/espeak-ng-data.tar.bz2', 7252012, '4135ccf82e1f40613491c0874d4945ae9e9c7840933d8e25a6f9e003d9ebf533');
