/// Minúsculas y sin tildes, para buscar sin pensar en cómo se escribe.
String plain(String s) {
  const from = 'áéíóúüñàèìòùçâêîôû', to = 'aeiouunaeioucaeiou';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString();
}
