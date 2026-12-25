String? spokenMath(String tex, bool es) {
  if (RegExp(r'\\begin\b|&|\\\\').hasMatch(tex)) return null;
  final t = _Tex(tex, es).all().replaceAll(RegExp(r'\s+'), ' ').replaceAll(' ,', ',').trim();
  return t.isEmpty || t.length > 220 ? null : t;
}

const _es = {
  'cdot': 'por', 'times': 'por', 'ast': 'por', 'div': 'entre', 'pm': 'más menos', 'mp': 'menos más', 'le': 'menor o igual que', 'leq': 'menor o igual que', 'ge': 'mayor o igual que', 'geq': 'mayor o igual que',
  'lt': 'menor que', 'gt': 'mayor que', 'll': 'mucho menor que', 'gg': 'mucho mayor que', 'neq': 'distinto de', 'ne': 'distinto de', 'approx': 'aproximadamente', 'sim': 'similar a', 'equiv': 'equivalente a', 'propto': 'proporcional a',
  'to': 'tiende a', 'rightarrow': 'da', 'longrightarrow': 'da', 'Rightarrow': 'implica', 'implies': 'implica', 'iff': 'si y solo si', 'Leftrightarrow': 'si y solo si', 'leftrightarrow': 'equivale a', 'infty': 'infinito', 'partial': 'derivada parcial de', 'nabla': 'nabla',
  'in': 'pertenece a', 'notin': 'no pertenece a', 'subset': 'contenido en', 'subseteq': 'contenido en', 'cup': 'unión', 'cap': 'intersección', 'emptyset': 'conjunto vacío', 'forall': 'para todo', 'exists': 'existe', 'neg': 'no', 'land': 'y', 'lor': 'o',
  'wedge': 'y', 'vee': 'o', 'ldots': 'etcétera', 'cdots': 'etcétera', 'dots': 'etcétera', 'circ': 'grados', 'degree': 'grados', 'angle': 'ángulo', 'perp': 'perpendicular a', 'parallel': 'paralelo a', 'mid': 'dado', 'prime': 'prima', 'sin': 'seno de', 'cos': 'coseno de', 'tan': 'tangente de',
  'ln': 'logaritmo neperiano de', 'log': 'logaritmo de', 'exp': 'exponencial de', 'det': 'determinante de', 'max': 'máximo', 'min': 'mínimo', 'hbar': 'hache barrada',
  'alpha': 'alfa', 'beta': 'beta', 'gamma': 'gamma', 'delta': 'delta', 'epsilon': 'épsilon', 'varepsilon': 'épsilon', 'zeta': 'zeta', 'eta': 'eta', 'theta': 'theta', 'iota': 'iota', 'kappa': 'kappa', 'lambda': 'lambda', 'mu': 'mu', 'nu': 'nu', 'xi': 'xi',
  'pi': 'pi', 'rho': 'ro', 'sigma': 'sigma', 'tau': 'tau', 'phi': 'fi', 'varphi': 'fi', 'chi': 'ji', 'psi': 'psi', 'omega': 'omega',
};
const _en = {
  'cdot': 'times', 'times': 'times', 'ast': 'times', 'div': 'divided by', 'pm': 'plus or minus', 'mp': 'minus or plus', 'le': 'less than or equal to', 'leq': 'less than or equal to', 'ge': 'greater than or equal to', 'geq': 'greater than or equal to',
  'lt': 'less than', 'gt': 'greater than', 'll': 'much less than', 'gg': 'much greater than', 'neq': 'not equal to', 'ne': 'not equal to', 'approx': 'approximately', 'sim': 'similar to', 'equiv': 'equivalent to', 'propto': 'proportional to',
  'to': 'tends to', 'rightarrow': 'gives', 'longrightarrow': 'gives', 'Rightarrow': 'implies', 'implies': 'implies', 'iff': 'if and only if', 'Leftrightarrow': 'if and only if', 'leftrightarrow': 'is equivalent to', 'infty': 'infinity', 'partial': 'partial', 'nabla': 'nabla',
  'in': 'in', 'notin': 'not in', 'subset': 'subset of', 'subseteq': 'subset of', 'cup': 'union', 'cap': 'intersection', 'emptyset': 'the empty set', 'forall': 'for all', 'exists': 'there exists', 'neg': 'not', 'land': 'and', 'lor': 'or',
  'wedge': 'and', 'vee': 'or', 'ldots': 'and so on', 'cdots': 'and so on', 'dots': 'and so on', 'circ': 'degrees', 'degree': 'degrees', 'angle': 'angle', 'perp': 'perpendicular to', 'parallel': 'parallel to', 'mid': 'given', 'prime': 'prime', 'sin': 'sine of', 'cos': 'cosine of', 'tan': 'tangent of',
  'ln': 'natural log of', 'log': 'log of', 'exp': 'exponential of', 'det': 'determinant of', 'max': 'maximum', 'min': 'minimum', 'hbar': 'h bar',
};

const _mute = {'left', 'right', 'big', 'Big', 'bigg', 'Bigg', 'displaystyle', 'textstyle', 'limits', 'nolimits', 'quad', 'qquad', 'boxed', 'mathrm', 'mathbf', 'mathbb', 'mathcal', 'mathit', 'mathsf', 'boldsymbol', 'operatorname', 'text', 'textbf', 'textit', 'ce'};

class _Tex {
  _Tex(this.s, this.es);
  final String s;
  final bool es;
  int i = 0;

  String w(String spanish, String english) => es ? spanish : english;

  String all() {
    final out = StringBuffer();
    while (i < s.length) {
      out.write(' ${_one()}');
    }
    return out.toString();
  }

  void _gap() {
    while (i < s.length && s[i].trim().isEmpty) {
      i++;
    }
  }

  String _sub(String inner) => _Tex(inner, es).all().replaceAll(RegExp(r'\s+'), ' ').trim();

  String _arg([String open = '{', String close = '}']) {
    _gap();
    if (i >= s.length) return '';
    if (s[i] == open) {
      var depth = 0;
      final from = i + 1;
      for (; i < s.length; i++) {
        if (s[i] == r'\' && i + 1 < s.length) {
          i++;
        } else if (s[i] == open) {
          depth++;
        } else if (s[i] == close && --depth == 0) {
          return s.substring(from, i++);
        }
      }
      return s.substring(from);
    }
    if (s[i] == r'\') {
      final m = RegExp(r'\\(?:[A-Za-z]+|.)').matchAsPrefix(s, i);
      if (m != null) {
        i = m.end;
        return m[0]!;
      }
    }
    return s[i++];
  }

  String _limits(String name, String of) {
    String? low, high;
    while (true) {
      _gap();
      if (s.startsWith(r'\limits', i)) {
        i += 7;
        continue;
      }
      if (i < s.length && s[i] == '_' && low == null) {
        i++;
        low = _sub(_arg());
      } else if (i < s.length && s[i] == '^' && high == null) {
        i++;
        high = _sub(_arg());
      } else {
        break;
      }
    }
    if (low != null && high != null) return '$name ${w('desde', 'from')} $low ${w('hasta', 'to')} $high $of';
    return low == null ? '$name $of' : '$name ${w('en', 'over')} $low $of';
  }

  String _one() {
    final c = s[i];
    if (c == r'\') return _command();
    if (c == '{') return _sub(_arg());
    i++;
    switch (c) {
      case '^':
        final e = _sub(_arg());
        return switch (e) {
          '2' => w('al cuadrado', 'squared'),
          '3' => w('al cubo', 'cubed'),
          '' => '',
          "'" || 'prima' || 'prime' => w('prima', 'prime'),
          'grados' || 'degrees' => e,
          'T' || 't' => w('traspuesta', 'transpose'),
          _ => w('elevado a $e', 'to the $e'),
        };
      case '_':
        return 'sub ${_sub(_arg())}';
      case '=':
        return w('igual a', 'equals');
      case '+':
        return w('más', 'plus');
      case '-' || '−':
        return w('menos', 'minus');
      case '*':
        return w('por', 'times');
      case '/':
        return w('entre', 'over');
      case '<':
        return w('menor que', 'less than');
      case '>':
        return w('mayor que', 'greater than');
      case "'":
        return w('prima', 'prime');
      case '!':
        return 'factorial';
      case '%':
        return w('por ciento', 'percent');
      case ',' || ';' || ':':
        return ',';
      case '(' || ')' || '[' || ']' || '|' || '}' || '~' || r'$' || '`':
        return '';
    }
    if (RegExp(r'\d').hasMatch(c)) {
      final m = RegExp(r'\d*(?:[.,]\d+)?').matchAsPrefix(s, i)!;
      i = m.end;
      return '$c${m[0]}';
    }
    final word = RegExp(r'\p{L}{3,}', unicode: true).matchAsPrefix(s, i - 1);
    if (word != null) {
      i = word.end;
      return word[0]!;
    }
    return c;
  }

  String _command() {
    final m = RegExp(r'\\([A-Za-z]+|.)?').matchAsPrefix(s, i)!;
    i = m.end;
    final name = m[1] ?? '';
    switch (name) {
      case 'frac' || 'dfrac' || 'tfrac' || 'cfrac':
        final a = _sub(_arg()), b = _sub(_arg());
        return a == '1' && b == '2' ? w('un medio', 'one half') : w('$a partido por $b,', '$a over $b,');
      case 'sqrt':
        _gap();
        final n = i < s.length && s[i] == '[' ? _sub(_arg('[', ']')) : '';
        final x = _sub(_arg());
        return switch (n) { '' || '2' => w('raíz de $x', 'square root of $x'), '3' => w('raíz cúbica de $x', 'cube root of $x'), _ => w('raíz $n de $x', '$n root of $x') };
      case 'sum':
        return _limits(w('suma', 'sum'), w('de', 'of'));
      case 'prod':
        return _limits(w('producto', 'product'), w('de', 'of'));
      case 'int':
        return _limits(w('integral', 'integral'), w('de', 'of'));
      case 'lim':
        return _limits(w('límite', 'limit'), w('de', 'of')).replaceFirst(w('límite en', 'limit over'), w('límite cuando', 'limit as'));
      case 'bar' || 'overline':
        return '${_sub(_arg())} ${w('media', 'bar')}';
      case 'hat' || 'widehat':
        return '${_sub(_arg())} ${w('estimada', 'hat')}';
      case 'vec' || 'overrightarrow':
        return 'vector ${_sub(_arg())}';
      case 'dot':
        return '${_sub(_arg())} ${w('punto', 'dot')}';
      case 'binom':
        final a = _sub(_arg()), b = _sub(_arg());
        return w('$a sobre $b', '$a choose $b');
      case 'text' || 'textbf' || 'textit' || 'mathrm' || 'operatorname' || 'ce':
        return _arg();
      case 'color' || 'textcolor':
        _arg();
        return '';
    }
    if (_mute.contains(name)) return '';
    if (name.isEmpty || !RegExp(r'^[A-Za-z]+$').hasMatch(name)) return name == ',' || name == ';' || name == ':' || name == '!' || name == ' ' ? '' : (name == '%' ? w('por ciento', 'percent') : '');
    final low = name[0].toLowerCase() + name.substring(1);
    return (es ? _es : _en)[name] ?? (es ? _es[low] : null) ?? name;
  }
}
