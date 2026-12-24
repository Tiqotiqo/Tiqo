import '../app/lang.dart';
import 'assistant.dart';

const _prices = <String, (double, double)>{
  'claude-fable-5-2': (8, 40),
  'claude-opus-5-6': (4, 20),
  'claude-sonnet-5-6': (2, 10),
  'claude-haiku-5-5': (.1, .5),
  'gpt-6.3-astra': (8, 40),
  'gpt-6.2-sol': (2, 10),
  'gpt-6.1-terra': (1, 5),
  'gpt-6-luna': (.1, .5),
  'gemini-3.8-flash': (1.5, 7.5),
  'gemini-helium': (1.5, 7.5),
  'openai/gpt-oss-120b': (.33, .71),
  'openai/gpt-oss-20b': (.17, .36),
  'qwen/qwen3.8-27b': (.8, 4),
  'mistral-small-latest': (.15, .6),
  'mistral-large-latest': (.7, 2.1),
  'deepseek-flash': (.3, 1.2),
  'deepseek-v4-pro': (1.32, 3.96),
};

const _in = 6000, _out = 700;

double? hundredQuestions(String model) {
  final p = _prices[model];
  return p == null ? null : (_in * p.$1 + _out * p.$2) / 1e6 * 100;
}

String costText(AiProvider p, String model) {
  if (p.kind == 'chatgpt') return tr('Included in your ChatGPT plan. It uses up its usage limit.', 'Va incluido en tu plan de ChatGPT. Gasta de su límite de uso.');
  if (p.id == 'custom') return tr('Depends on what you connect. If it runs on your computer, it\'s free.', 'Depende de lo que conectes. Si corre en tu ordenador, es gratis.');
  if (p.local) return tr('Free: your computer does the work.', 'Gratis: trabaja tu ordenador.');
  final h = hundredQuestions(model);
  final about = h == null
      ? tr('You pay for what you use. The price depends on the model: look at it on ${p.name}\'s website.', 'Pagas lo que usas. El precio depende del modelo: míralo en la web de ${p.name}.')
      : h < .1
          ? tr('100 questions cost less than 10 cents.', '100 preguntas cuestan menos de 10 céntimos de dólar.')
          : tr('100 questions cost about \$${h.toStringAsFixed(2)}.', '100 preguntas cuestan unos ${h.toStringAsFixed(2).replaceAll('.', ',')} \$.');
  return switch (p.id) {
    'gemini' when model != 'gemini-4-carbon' && model != 'gemini-4-neon' => tr('Free up to a daily limit; on the free plan Google may use what you send to improve its products. If you turn on payment: $about', 'Gratis hasta un límite al día; en el plan gratis Google puede usar lo que envías para mejorar sus productos. Si activas el pago: $about'),
    'groq' => tr('Free up to a daily limit. If you turn on payment: $about', 'Gratis hasta un límite al día. Si activas el pago: $about'),
    _ => h == null ? about : tr('$about Long files cost more.', '$about Con archivos largos, más.'),
  };
}
