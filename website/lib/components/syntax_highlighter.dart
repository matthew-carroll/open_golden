import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

enum SyntaxLanguage {
  bash,
  dart,
  swift,
  kotlin,
  typescript,
  python,
  rust,
  csharp,
}

/// Pure-Dart lexical syntax highlighter producing SSR- and hydration-ready
/// Jaspr `<span>` token trees with zero flash of unstyled code.
class SyntaxHighlighter {
  const SyntaxHighlighter._();

  static List<Component> highlight(String source, SyntaxLanguage language) {
    if (language == SyntaxLanguage.bash) {
      return _highlightBash(source);
    }
    return _highlightCode(source, language);
  }

  static List<Component> _highlightBash(String source) {
    final builder = _TokenCollector();
    final lines = source.split('\n');

    for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      if (lineIdx > 0) {
        builder.addPlain('\n');
      }
      final line = lines[lineIdx];
      var i = 0;

      // Leading whitespace
      while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
        i++;
      }
      if (i > 0) {
        builder.addPlain(line.substring(0, i));
      }
      if (i >= line.length) continue;

      // Full-line comment
      if (line[i] == '#') {
        builder.addToken('tok-comment', line.substring(i));
        continue;
      }

      var wordIndex = 0;
      while (i < line.length) {
        final ch = line[i];

        if (ch == ' ' || ch == '\t') {
          final start = i;
          while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
            i++;
          }
          builder.addPlain(line.substring(start, i));
          continue;
        }

        // Inline comment preceded by whitespace
        if (ch == '#' && i > 0 && (line[i - 1] == ' ' || line[i - 1] == '\t')) {
          builder.addToken('tok-comment', line.substring(i));
          break;
        }

        // Quoted string
        if (ch == '"' || ch == "'") {
          final quote = ch;
          final start = i;
          i++;
          while (i < line.length) {
            if (line[i] == '\\' && i + 1 < line.length) {
              i += 2;
              continue;
            }
            if (line[i] == quote) {
              i++;
              break;
            }
            i++;
          }
          builder.addToken('tok-string', line.substring(start, i));
          wordIndex++;
          continue;
        }

        // Read shell word
        final start = i;
        while (i < line.length && line[i] != ' ' && line[i] != '\t') {
          i++;
        }
        final word = line.substring(start, i);

        if (word.startsWith('-')) {
          builder.addToken('tok-keyword', word);
        } else if (wordIndex == 0) {
          builder.addToken('tok-type', word);
        } else if (_bashSubcommands.contains(word)) {
          builder.addToken('tok-func', word);
        } else {
          builder.addToken('tok-string', word);
        }
        wordIndex++;
      }
    }

    return builder.build();
  }

  static List<Component> _highlightCode(String source, SyntaxLanguage lang) {
    final builder = _TokenCollector();
    final keywords = _keywordsFor(lang);
    final builtinTypes = _builtinTypesFor(lang);
    final constants = _constantsFor(lang);

    final len = source.length;
    var i = 0;
    var parenDepth = 0;
    var braceDepth = 0;
    String? prevWord;
    String? prevNonSpaceChar;

    while (i < len) {
      final ch = source[i];

      // Whitespace
      if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
        final start = i;
        while (i < len && (source[i] == ' ' || source[i] == '\t' || source[i] == '\n' || source[i] == '\r')) {
          i++;
        }
        builder.addPlain(source.substring(start, i));
        continue;
      }

      // Python '#' line comments
      if (lang == SyntaxLanguage.python && ch == '#') {
        final start = i;
        while (i < len && source[i] != '\n') {
          i++;
        }
        builder.addToken('tok-comment', source.substring(start, i));
        continue;
      }

      // C-family '//' line comments and '/* ... */' block comments
      if (lang != SyntaxLanguage.python && ch == '/' && i + 1 < len) {
        if (source[i + 1] == '/') {
          final start = i;
          while (i < len && source[i] != '\n') {
            i++;
          }
          builder.addToken('tok-comment', source.substring(start, i));
          continue;
        }
        if (source[i + 1] == '*') {
          final start = i;
          i += 2;
          while (i + 1 < len && !(source[i] == '*' && source[i + 1] == '/')) {
            i++;
          }
          i = (i + 1 < len) ? i + 2 : len;
          builder.addToken('tok-comment', source.substring(start, i));
          continue;
        }
      }

      // Double- or single-quoted strings
      if (ch == '"' || ch == "'") {
        // In Rust, guard against lifetimes if no matching "'" exists on line
        if (lang == SyntaxLanguage.rust && ch == "'") {
          final closeIdx = source.indexOf("'", i + 1);
          final nlIdx = source.indexOf('\n', i + 1);
          if (closeIdx == -1 || (nlIdx != -1 && closeIdx > nlIdx) || closeIdx > i + 6) {
            final start = i;
            i++;
            while (i < len && _isIdentPart(source.codeUnitAt(i))) {
              i++;
            }
            builder.addToken('tok-constant', source.substring(start, i));
            prevNonSpaceChar = "'";
            continue;
          }
        }

        final quote = ch;
        final start = i;
        // Triple-quoted strings (Dart / Python / Swift / Kotlin)
        if (i + 2 < len && source[i + 1] == quote && source[i + 2] == quote) {
          i += 3;
          while (i + 2 < len && !(source[i] == quote && source[i + 1] == quote && source[i + 2] == quote)) {
            if (source[i] == '\\') {
              i += 2;
              continue;
            }
            i++;
          }
          i = (i + 2 < len) ? i + 3 : len;
        } else {
          i++;
          while (i < len && source[i] != '\n') {
            if (source[i] == '\\' && i + 1 < len) {
              i += 2;
              continue;
            }
            if (source[i] == quote) {
              i++;
              break;
            }
            i++;
          }
        }
        builder.addToken('tok-string', source.substring(start, i));
        prevNonSpaceChar = quote;
        prevWord = null;
        continue;
      }

      // Swift leading-dot enum shorthand (e.g. `sceneType: .golden`)
      if (lang == SyntaxLanguage.swift &&
          ch == '.' &&
          i + 1 < len &&
          _isIdentStart(source.codeUnitAt(i + 1)) &&
          (prevNonSpaceChar == null ||
              prevNonSpaceChar == ':' ||
              prevNonSpaceChar == '=' ||
              prevNonSpaceChar == ',' ||
              prevNonSpaceChar == '(' ||
              prevNonSpaceChar == '[')) {
        var end = i + 1;
        while (end < len && _isIdentPart(source.codeUnitAt(end))) {
          end++;
        }
        final nextChar = _peekNonSpace(source, end);
        if (nextChar != '(') {
          builder.addToken('tok-constant', source.substring(i, end));
          prevWord = source.substring(i + 1, end);
          prevNonSpaceChar = prevWord[prevWord.length - 1];
          i = end;
          continue;
        }
      }

      // Numeric literals
      if (_isDigit(ch.codeUnitAt(0))) {
        final start = i;
        i++;
        while (i < len) {
          final c = source[i];
          if (_isDigit(c.codeUnitAt(0)) ||
              c == '_' ||
              (c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 70) ||
              (c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 102) ||
              c == 'x' ||
              c == 'X' ||
              c == 'b' ||
              c == 'B' ||
              c == 'o' ||
              c == 'O') {
            i++;
          } else if (c == '.' && i + 1 < len && _isDigit(source.codeUnitAt(i + 1))) {
            i += 2;
          } else {
            break;
          }
        }
        builder.addToken('tok-number', source.substring(start, i));
        prevNonSpaceChar = '0';
        prevWord = null;
        continue;
      }

      // Identifiers, keywords, types, functions, macros, properties
      if (_isIdentStart(ch.codeUnitAt(0))) {
        final start = i;
        i++;
        while (i < len && _isIdentPart(source.codeUnitAt(i))) {
          i++;
        }
        var word = source.substring(start, i);

        // Rust macro invocation `println!`, `vec!`, `assert!`
        if (lang == SyntaxLanguage.rust && i < len && source[i] == '!') {
          i++;
          word = source.substring(start, i);
          builder.addToken('tok-func', word);
          prevWord = word;
          prevNonSpaceChar = '!';
          continue;
        }

        final nextNonSpaceIdx = _nextNonSpaceIndex(source, i);
        final nextChar = nextNonSpaceIdx < len ? source[nextNonSpaceIdx] : '';
        final nextNextChar = nextNonSpaceIdx + 1 < len ? source[nextNonSpaceIdx + 1] : '';

        final isSingleColonAfter = nextChar == ':' && nextNextChar != ':';
        final isSingleEqualsAfter = nextChar == '=' && nextNextChar != '=' && nextNextChar != '>';
        final isCallAfter = nextChar == '(';
        final isAfterDot = prevNonSpaceChar == '.';

        String? tokenClass;

        if (isAfterDot && isCallAfter) {
          // Method invocation (`OpenGolden.write(`, `File.ReadAllBytes(`, `.package(`)
          tokenClass = 'tok-func';
        } else if (keywords.contains(word) && !isAfterDot && !isSingleColonAfter) {
          tokenClass = 'tok-keyword';
        } else if (constants.contains(word) && !isSingleColonAfter) {
          tokenClass = 'tok-constant';
        } else if (builtinTypes.contains(word) && !isSingleColonAfter) {
          tokenClass = 'tok-type';
        } else if (_isAllCapsConstant(word)) {
          tokenClass = 'tok-constant';
        } else if (_isFunctionDeclKeyword(prevWord, lang)) {
          tokenClass = 'tok-func';
        } else if (isSingleColonAfter &&
            prevWord != 'const' &&
            prevWord != 'let' &&
            prevWord != 'var' &&
            prevWord != 'case') {
          // Named argument / object property / struct field (`sceneType:`, `bounds:`)
          tokenClass = 'tok-prop';
        } else if ((lang == SyntaxLanguage.python || lang == SyntaxLanguage.kotlin) &&
            parenDepth > 0 &&
            isSingleEqualsAfter) {
          // Named parameter in Python / Kotlin (`scene_type=...`, `hostOs = ...`)
          tokenClass = 'tok-prop';
        } else if (lang == SyntaxLanguage.csharp &&
            braceDepth > 0 &&
            !isAfterDot &&
            prevWord != 'var' &&
            prevWord != 'using' &&
            isSingleEqualsAfter &&
            _isUpperAscii(word.codeUnitAt(0))) {
          // C# object initializer property (`SceneType = ...`, `HostOs = ...`)
          tokenClass = 'tok-prop';
        } else if (_isUpperAscii(word.codeUnitAt(0))) {
          tokenClass = 'tok-type';
        } else if (isCallAfter) {
          tokenClass = 'tok-func';
        } else if (isAfterDot) {
          tokenClass = 'tok-prop';
        }

        if (tokenClass != null) {
          builder.addToken(tokenClass, word);
        } else {
          builder.addPlain(word);
        }

        prevWord = word;
        prevNonSpaceChar = word[word.length - 1];
        continue;
      }

      // Track bracket depths & emit punctuation / operators
      if (ch == '(') {
        parenDepth++;
      } else if (ch == ')' && parenDepth > 0) {
        parenDepth--;
      } else if (ch == '{') {
        braceDepth++;
      } else if (ch == '}' && braceDepth > 0) {
        braceDepth--;
      }

      builder.addToken('tok-punct', ch);
      prevNonSpaceChar = ch;
      if (ch != '?' && ch != '.') {
        prevWord = null;
      }
      i++;
    }

    return builder.build();
  }

  static bool _isDigit(int code) => code >= 48 && code <= 57;

  static bool _isUpperAscii(int code) => code >= 65 && code <= 90;

  static bool _isIdentStart(int code) =>
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      code == 95 || // _
      code == 36; // $

  static bool _isIdentPart(int code) => _isIdentStart(code) || _isDigit(code);

  static bool _isAllCapsConstant(String word) {
    if (word.length < 2) return false;
    var hasLetter = false;
    for (var i = 0; i < word.length; i++) {
      final c = word.codeUnitAt(i);
      if (c >= 65 && c <= 90) {
        hasLetter = true;
      } else if (c == 95 || (c >= 48 && c <= 57)) {
        continue;
      } else {
        return false;
      }
    }
    return hasLetter;
  }

  static bool _isFunctionDeclKeyword(String? prevWord, SyntaxLanguage lang) {
    if (prevWord == null) return false;
    return switch (lang) {
      SyntaxLanguage.rust => prevWord == 'fn',
      SyntaxLanguage.kotlin => prevWord == 'fun',
      SyntaxLanguage.python => prevWord == 'def',
      SyntaxLanguage.swift => prevWord == 'func',
      SyntaxLanguage.typescript => prevWord == 'function',
      _ => false,
    };
  }

  static int _nextNonSpaceIndex(String s, int from) {
    var idx = from;
    while (idx < s.length && (s[idx] == ' ' || s[idx] == '\t')) {
      idx++;
    }
    return idx;
  }

  static String _peekNonSpace(String s, int from) {
    final idx = _nextNonSpaceIndex(s, from);
    return idx < s.length ? s[idx] : '';
  }

  static const _bashSubcommands = <String>{
    'pub',
    'add',
    'install',
    'package',
    'run',
    'test',
    'build',
  };

  static Set<String> _keywordsFor(SyntaxLanguage lang) => switch (lang) {
    SyntaxLanguage.dart => const {
      'import',
      'export',
      'library',
      'part',
      'void',
      'final',
      'const',
      'var',
      'late',
      'class',
      'enum',
      'extends',
      'implements',
      'with',
      'return',
      'if',
      'else',
      'switch',
      'case',
      'default',
      'for',
      'while',
      'do',
      'in',
      'is',
      'as',
      'on',
      'new',
      'async',
      'await',
      'try',
      'catch',
      'finally',
      'throw',
      'rethrow',
    },
    SyntaxLanguage.swift => const {
      'import',
      'let',
      'var',
      'func',
      'struct',
      'class',
      'enum',
      'protocol',
      'extension',
      'return',
      'if',
      'else',
      'guard',
      'switch',
      'case',
      'default',
      'where',
      'for',
      'in',
      'do',
      'try',
      'catch',
      'throws',
      'throw',
      'async',
      'await',
      'init',
    },
    SyntaxLanguage.kotlin => const {
      'import',
      'package',
      'fun',
      'val',
      'var',
      'class',
      'data',
      'object',
      'interface',
      'enum',
      'return',
      'if',
      'else',
      'when',
      'for',
      'in',
      'is',
      'as',
      'try',
      'catch',
      'finally',
      'throw',
    },
    SyntaxLanguage.typescript => const {
      'import',
      'export',
      'from',
      'type',
      'interface',
      'const',
      'let',
      'var',
      'function',
      'class',
      'enum',
      'return',
      'if',
      'else',
      'switch',
      'case',
      'default',
      'for',
      'of',
      'in',
      'as',
      'new',
      'async',
      'await',
      'try',
      'catch',
      'finally',
      'throw',
      'typeof',
      'instanceof',
    },
    SyntaxLanguage.python => const {
      'from',
      'import',
      'as',
      'def',
      'class',
      'return',
      'if',
      'elif',
      'else',
      'for',
      'while',
      'in',
      'is',
      'not',
      'and',
      'or',
      'assert',
      'try',
      'except',
      'finally',
      'raise',
      'with',
      'pass',
      'lambda',
      'async',
      'await',
    },
    SyntaxLanguage.rust => const {
      'use',
      'mod',
      'pub',
      'fn',
      'let',
      'mut',
      'const',
      'static',
      'struct',
      'enum',
      'trait',
      'impl',
      'type',
      'where',
      'for',
      'in',
      'if',
      'else',
      'match',
      'return',
      'loop',
      'while',
      'as',
      'ref',
      'move',
      'unsafe',
      'async',
      'await',
    },
    SyntaxLanguage.csharp => const {
      'using',
      'namespace',
      'class',
      'struct',
      'record',
      'interface',
      'enum',
      'public',
      'private',
      'internal',
      'static',
      'readonly',
      'const',
      'var',
      'new',
      'return',
      'if',
      'else',
      'switch',
      'case',
      'default',
      'when',
      'foreach',
      'for',
      'in',
      'is',
      'as',
      'out',
      'try',
      'catch',
      'finally',
      'throw',
      'async',
      'await',
      'void',
    },
    SyntaxLanguage.bash => const {},
  };

  static Set<String> _builtinTypesFor(SyntaxLanguage lang) => switch (lang) {
    SyntaxLanguage.dart => const {
      'int',
      'double',
      'num',
      'bool',
      'String',
      'List',
      'Map',
      'Set',
    },
    SyntaxLanguage.swift => const {
      'Int',
      'Double',
      'Float',
      'Bool',
      'String',
      'Data',
      'URL',
    },
    SyntaxLanguage.kotlin => const {
      'Int',
      'Long',
      'Double',
      'Float',
      'Boolean',
      'ByteArray',
      'String',
      'List',
      'Map',
    },
    SyntaxLanguage.typescript => const {
      'string',
      'number',
      'boolean',
      'Uint8Array',
      'Record',
      'Array',
      'Promise',
    },
    SyntaxLanguage.python => const {
      'int',
      'float',
      'str',
      'bytes',
      'bool',
      'list',
      'dict',
    },
    SyntaxLanguage.rust => const {
      'u8',
      'u16',
      'u32',
      'u64',
      'usize',
      'i8',
      'i16',
      'i32',
      'i64',
      'isize',
      'f32',
      'f64',
      'bool',
      'char',
      'str',
      'String',
      'Vec',
      'Option',
      'Result',
      'Default',
    },
    SyntaxLanguage.csharp => const {
      'byte',
      'int',
      'long',
      'double',
      'float',
      'decimal',
      'bool',
      'string',
      'object',
    },
    SyntaxLanguage.bash => const {},
  };

  static Set<String> _constantsFor(SyntaxLanguage lang) => switch (lang) {
    SyntaxLanguage.dart => const {'true', 'false', 'null'},
    SyntaxLanguage.swift => const {'true', 'false', 'nil'},
    SyntaxLanguage.kotlin => const {'true', 'false', 'null'},
    SyntaxLanguage.typescript => const {'true', 'false', 'null', 'undefined'},
    SyntaxLanguage.python => const {'True', 'False', 'None'},
    SyntaxLanguage.rust => const {'true', 'false', 'None', 'Some', 'Ok', 'Err'},
    SyntaxLanguage.csharp => const {'true', 'false', 'null'},
    SyntaxLanguage.bash => const {},
  };
}

class _TokenCollector {
  final List<Component> _nodes = [];
  String? _currentClass;
  final StringBuffer _buffer = StringBuffer();

  void addPlain(String text) {
    if (text.isEmpty) return;
    if (_currentClass != null) {
      _flush();
    }
    _buffer.write(text);
  }

  void addToken(String className, String text) {
    if (text.isEmpty) return;
    if (_currentClass != className) {
      _flush();
      _currentClass = className;
    }
    _buffer.write(text);
  }

  void _flush() {
    if (_buffer.isEmpty) return;
    final content = _buffer.toString();
    _buffer.clear();
    final cls = _currentClass;
    _currentClass = null;
    if (cls == null) {
      _nodes.add(.text(content));
    } else {
      _nodes.add(span(classes: cls, [.text(content)]));
    }
  }

  List<Component> build() {
    _flush();
    return _nodes;
  }
}
