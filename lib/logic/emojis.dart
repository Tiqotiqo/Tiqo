import 'epub.dart' show foldText;

class Emoji {
  const Emoji(this.text, this.es, this.en, {this.sticker});
  final String text, es, en;

  final String? sticker;
}

const _raw = '''
😀 sonrisa feliz contento|grin happy smile
😄 risa alegre|smile joy happy
😂 llorar de risa carcajada|joy lol laugh tears
🤣 partirse carcajada|rofl laugh
😊 contento sonrojo|blush happy
🙂 sonrisa leve|slight smile
😉 guiño|wink
😍 enamorado ojos corazon|heart eyes love
🥰 cariño amor|smiling hearts love
😘 beso|kiss
😎 gafas guay sol|cool sunglasses
🤓 empollon friki estudiar|nerd study
🧐 monoculo analizar|monocle inspect
🤔 pensar duda|thinking hmm
🤨 ceja sospecha|raised eyebrow
😐 neutro serio|neutral
😴 dormir sueño|sleep sleeping
🥱 bostezo cansado|yawn tired
😅 sudor apuro|sweat smile phew
😬 mueca tension|grimace
😭 llorar|sob cry
😢 triste lagrima|cry sad tear
😞 decepcion triste|disappointed sad
😤 orgullo enfado|triumph huff
😡 enfado rabia|angry rage
🤯 cabeza explota|mind blown exploding
😱 grito miedo|scream fear
😰 ansiedad agobio|anxious sweat
😵 mareo|dizzy
🥳 fiesta celebrar|party celebrate
🤩 estrellas alucinar|star struck wow
😇 angel bueno|innocent angel
🤗 abrazo|hug
🤫 silencio|shush quiet
🫠 derretirse|melting
🤒 fiebre enfermo|sick fever
🤖 robot|robot ai
👻 fantasma|ghost
💀 calavera muerto|skull dead
💩 caca|poop
👍 bien pulgar arriba vale|thumbs up ok good
👎 mal pulgar abajo|thumbs down bad
👏 aplauso|clap applause
🙌 manos arriba celebrar|raised hands hooray
🙏 gracias por favor rezar|pray thanks please
👋 hola adios saludo|wave hello bye
💪 fuerza musculo animo|muscle strong
🤝 trato acuerdo|handshake deal
✌️ victoria paz|victory peace
🤞 suerte dedos cruzados|fingers crossed luck
👌 perfecto ok|ok perfect
👉 señalar derecha|point right
👈 señalar izquierda|point left
👇 señalar abajo|point down
☝️ señalar arriba|point up
✍️ escribir mano|writing hand
👀 ojos mirar|eyes look
🧠 cerebro memoria|brain memory
❤️ corazon rojo amor|heart red love
🧡 corazon naranja|orange heart
💛 corazon amarillo|yellow heart
💚 corazon verde|green heart
💙 corazon azul|blue heart
💜 corazon morado|purple heart
🖤 corazon negro|black heart
💔 corazon roto|broken heart
💯 cien perfecto|hundred perfect
✨ brillos magia|sparkles magic
⭐ estrella favorito|star favorite
🌟 estrella brillante|glowing star
🔥 fuego racha|fire lit streak
💥 explosion|boom collision
💡 idea bombilla|idea bulb light
⚡ rayo energia rapido|zap lightning energy fast
🎉 fiesta confeti celebrar|tada party confetti
🎊 confeti|confetti ball
🎁 regalo|gift present
🎂 tarta cumpleaños|birthday cake
🏆 trofeo ganar|trophy win
🥇 oro primero medalla|gold medal first
🏅 medalla|medal
🎯 diana objetivo meta|target goal dart
🚀 cohete lanzar|rocket launch
✅ hecho listo check|check done
✔️ marca bien|check mark
❌ mal cruz no|cross no wrong
❗ exclamacion importante|exclamation important
❓ pregunta duda|question
‼️ muy importante|double exclamation
⚠️ aviso cuidado advertencia|warning careful
🚫 prohibido|forbidden no
⛔ alto stop|no entry stop
🔴 circulo rojo|red circle
🟠 circulo naranja|orange circle
🟡 circulo amarillo|yellow circle
🟢 circulo verde|green circle
🔵 circulo azul|blue circle
🟣 circulo morado|purple circle
➡️ flecha derecha|arrow right
⬅️ flecha izquierda|arrow left
⬆️ flecha arriba|arrow up
⬇️ flecha abajo|arrow down
🔁 repetir repaso|repeat loop
➕ mas sumar|plus add
➖ menos restar|minus subtract
➗ dividir|divide
✖️ multiplicar por|multiply times
♾️ infinito|infinity
📚 libros estudiar|books study
📖 libro abierto leer|open book read
📕 libro rojo|red book
📗 libro verde|green book
📘 libro azul|blue book
📙 libro naranja|orange book
📓 cuaderno libreta|notebook
📝 nota apuntes escribir|memo note write
✏️ lapiz|pencil
🖊️ boli|pen
🖍️ cera pintar|crayon
📌 chincheta fijar|pushpin pin
📍 lugar ubicacion|location pin
📎 clip adjunto|paperclip attach
🔖 marcador|bookmark
✂️ tijeras cortar|scissors cut
📏 regla|ruler
📐 escuadra geometria|triangle ruler geometry
🧮 abaco calcular|abacus math
📅 calendario fecha|calendar date
📆 calendario dia|calendar day
⏰ alarma despertador|alarm clock
⏳ reloj arena tiempo|hourglass time
⏱️ cronometro|stopwatch timer
🗂️ archivador carpetas|dividers folders
📁 carpeta|folder
📂 carpeta abierta|open folder
📄 documento pagina|page document
📊 grafico barras|bar chart
📈 grafico sube|chart up
📉 grafico baja|chart down
📦 caja paquete|box package
📬 buzon correo|mailbox mail
✉️ carta correo|envelope email
🎓 graduacion universidad|graduation university
🏫 colegio escuela|school
🎒 mochila|backpack
🔬 microscopio ciencia|microscope science
🔭 telescopio astronomia|telescope astronomy
🧪 tubo quimica|test tube chemistry
🧬 adn genetica biologia|dna biology
⚗️ alambique quimica|alembic chemistry
🧲 iman fisica|magnet physics
⚛️ atomo fisica|atom physics
🌡️ temperatura|thermometer
🦠 microbio bacteria|microbe bacteria
💊 pastilla medicina|pill medicine
🩺 medico salud|stethoscope health
🌍 tierra mundo geografia|earth world
🗺️ mapa|map
🏛️ historia arte museo|classical history museum
⚖️ derecho ley justicia|scales law
💻 ordenador portatil|laptop computer
🖥️ pantalla|desktop
⌨️ teclado|keyboard
📱 movil telefono|phone mobile
💾 guardar disquete|save floppy
🔍 buscar lupa|search magnifier
🔒 candado cerrado|lock
🔓 candado abierto|unlock
🔑 llave clave|key
🔧 herramienta arreglar|wrench fix
⚙️ ajustes engranaje|gear settings
🔗 enlace|link
🐛 error bicho|bug
💬 mensaje hablar|speech chat
💭 pensamiento|thought
🔔 campana aviso|bell
🔕 silencio sin aviso|mute bell
🔊 sonido alto|loud sound
🎵 musica nota|music note
🎧 cascos auriculares|headphones
🎤 microfono cantar|microphone
🎸 guitarra|guitar
🎹 piano|piano
🎨 arte pintura|art palette
🎭 teatro|theatre
🎬 cine claqueta|clapper movie
📷 camara foto|camera photo
🎮 videojuego jugar|game controller
🎲 dado azar|dice
♟️ ajedrez|chess
🧩 puzle pieza|puzzle
⚽ futbol|soccer football
🏀 baloncesto|basketball
🎾 tenis|tennis
🏃 correr|run running
🚴 bici ciclismo|bike cycling
🏊 nadar|swim
🧘 meditar yoga calma|meditate yoga
🏋️ gimnasio pesas|gym weights
😌 calma alivio|relieved calm
☕ cafe|coffee
🍵 te infusion|tea
💧 agua gota|water drop
🍎 manzana|apple
🍌 platano|banana
🍕 pizza|pizza
🍔 hamburguesa|burger
🍝 pasta espagueti|pasta
🥗 ensalada|salad
🍪 galleta|cookie
🍫 chocolate|chocolate
🍿 palomitas|popcorn
🍺 cerveza|beer
🌞 sol mañana|sun morning
🌙 luna noche|moon night
☁️ nube|cloud
🌧️ lluvia|rain
❄️ nieve frio|snow cold
🌈 arcoiris|rainbow
🌊 ola mar|wave sea
🌱 brote crecer|seedling grow
🌳 arbol|tree
🌸 flor cerezo|blossom flower
🌻 girasol|sunflower
🍂 otoño hojas|autumn leaves
🍀 trebol suerte|clover luck
🐶 perro|dog
🐱 gato|cat
🦊 zorro|fox
🐻 oso|bear
🐼 panda|panda
🦉 buho|owl
🐢 tortuga lento|turtle slow
🦋 mariposa|butterfly
🐝 abeja|bee
🏠 casa|house home
🏖️ playa vacaciones|beach vacation
🏔️ montaña|mountain
⛺ acampar tienda|camping tent
✈️ avion viaje|plane travel
🚆 tren|train
🚗 coche|car
🚌 autobus|bus
💰 dinero|money bag
💶 euro billete|euro
💳 tarjeta pagar|card pay
🛒 compra carrito|shopping cart
🧹 limpiar escoba|clean broom
🛏️ cama|bed
🚿 ducha|shower
🎄 navidad arbol|christmas tree
🎃 halloween calabaza|pumpkin halloween
🇪🇸 españa bandera|spain flag
🇬🇧 reino unido ingles bandera|uk english flag
🇫🇷 francia frances bandera|france french flag
🇩🇪 alemania aleman bandera|germany german flag
🇮🇹 italia italiano bandera|italy italian flag
''';

const tiqoFaces = [
  ('happy', 'feliz', 'happy', 'contento alegre', 'smile glad', '😊'),
  ('think', 'pensando', 'thinking', 'duda pensar', 'think hmm', '🤔'),
  ('sleep', 'dormido', 'sleepy', 'dormir sueño cansado', 'sleep tired', '😴'),
  ('party', 'celebrando', 'party', 'fiesta celebrar logro', 'celebrate tada', '🥳'),
  ('study', 'estudiando', 'studying', 'estudiar libro leer', 'study read book', '🤓'),
  ('stress', 'agobiado', 'stressed', 'agobio estres examen', 'stress exam sweat', '😰'),
  ('love', 'enamorado', 'love', 'amor corazon', 'heart', '😍'),
  ('proud', 'orgulloso', 'proud', 'orgullo estrella bien', 'star win', '🌟'),
  ('idea', 'idea', 'idea', 'bombilla ocurrencia', 'bulb light', '💡'),
  ('wow', 'sorpresa', 'surprised', 'alucinar asombro', 'wow shock', '😮'),
  ('write', 'apuntando', 'writing', 'escribir apuntes lapiz', 'write note pencil', '✍️'),
  ('coffee', 'cafe', 'coffee', 'descanso pausa taza', 'break mug', '☕'),
];

const stickerSource = r':tiqo-([a-z]{2,14}):';

String? stickerKey(String name) {
  for (final f in tiqoFaces) {
    if (f.$2 == name || f.$3 == name) return f.$1;
  }
  return null;
}

String stickersToEmoji(String s) => s.replaceAllMapped(RegExp(stickerSource), (m) {
      final k = stickerKey(m[1]!);
      return k == null ? m[0]! : tiqoFaces.firstWhere((f) => f.$1 == k).$6;
    });

List<Emoji> tiqoStickers({required bool es}) => [for (final f in tiqoFaces) Emoji(':tiqo-${es ? f.$2 : f.$3}:', 'tiqo ${f.$2} ${f.$4}', 'tiqo ${f.$3} ${f.$5}', sticker: f.$1)];

final emojis = [
  for (final l in _raw.trim().split('\n'))
    () {
      final at = l.indexOf(' '), names = l.substring(at + 1).split('|');
      return Emoji(l.substring(0, at), names[0], names[1]);
    }(),
];

List<Emoji> findEmoji(String q, {required bool es, List<String> recent = const [], int max = 40}) {
  final f = foldText(q.replaceAll(RegExp(r'[_-]'), ' ').trim());
  final all = [...tiqoStickers(es: es), ...emojis];
  if (f.isEmpty) {
    final by = {for (final e in all) e.text: e};
    return {for (final r in recent) ?by[r], ...all}.take(max).toList();
  }
  int score(Emoji e) {
    int of(String names) {
      final n = foldText(names);
      if (n == f || n.split(' ').first == f) return 0;
      if (n.startsWith(f)) return 1;
      if (n.contains(' $f')) return 2;
      return f.split(' ').every((w) => (' $n').contains(' $w')) ? 3 : 9;
    }

    final a = of(es ? e.es : e.en), b = of(es ? e.en : e.es);
    return a < 9 ? a : (b < 9 ? b + 4 : 99);
  }

  final hits = [for (final (i, e) in all.indexed) if (score(e) case final n when n < 99) (n - (recent.contains(e.text) ? .5 : 0), i, e)]
    ..sort((a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1));
  return [for (final h in hits.take(max)) h.$3];
}

final _colon = RegExp(r'(?:^|[\s(\[{¡¿"«*_>])(:([\p{L}][\p{L}\d_-]{1,20}))$', unicode: true);

(int, String)? emojiQuery(String text, int at) {
  if (at < 3 || at > text.length) return null;
  final ls = text.lastIndexOf('\n', at - 1) + 1, line = text.substring(ls, at);
  final m = _colon.firstMatch(line);
  if (m == null) return null;
  final start = at - m[1]!.length, before = line.substring(0, line.length - m[1]!.length);
  if ('`'.allMatches(before).length.isOdd || r'$'.allMatches(before).length.isOdd) return null;
  var fence = false, math = false;
  for (final l in text.substring(0, ls).split('\n')) {
    final s = l.trimLeft();
    if (s.startsWith('```') || s.startsWith('~~~')) {
      fence = !fence;
    } else if (!fence && s.trimRight() == r'$$') {
      math = !math;
    }
  }
  return fence || math ? null : (start, m[2]!);
}
