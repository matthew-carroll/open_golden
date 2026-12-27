import 'dart:async';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import '../data/docs_data.dart';
import 'syntax_highlighter.dart';

@client
class DocsInteractive extends StatefulComponent {
  const DocsInteractive({super.key});

  @override
  State<DocsInteractive> createState() => _DocsInteractiveState();
}

class _DocsInteractiveState extends State<DocsInteractive> {
  String _selectedLangId = docsLanguages.first.id;
  String _selectedGoalId = docsGoalGroups.first.goals.first.id;
  bool _langMenuOpen = false;
  bool _mobileNavOpen = false;
  String? _copiedKey;
  Timer? _copyResetTimer;
  JSFunction? _urlListener;
  JSFunction? _outsideClickListener;
  JSFunction? _keydownListener;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;

    _syncFromLocation();
    _urlListener = ((web.Event _) => _syncFromLocation()).toJS;
    web.window.addEventListener('hashchange', _urlListener);
    web.window.addEventListener('popstate', _urlListener);

    _outsideClickListener = ((web.Event event) {
      if (!_langMenuOpen && !_mobileNavOpen) return;
      final target = event.target;
      var closeLang = _langMenuOpen;
      var closeMobileNav = _mobileNavOpen;
      if (target != null && target.isA<web.Element>()) {
        final element = target as web.Element;
        if (element.closest('.docs-lang-dropdown') != null) {
          closeLang = false;
        }
        if (element.closest('.docs-nav') != null) {
          closeMobileNav = false;
        }
      }
      if (!closeLang && !closeMobileNav) return;
      setState(() {
        if (closeLang) _langMenuOpen = false;
        if (closeMobileNav) _mobileNavOpen = false;
      });
    }).toJS;
    web.document.addEventListener('click', _outsideClickListener);

    _keydownListener = ((web.Event event) {
      if (!_langMenuOpen && !_mobileNavOpen) return;
      if (event.isA<web.KeyboardEvent>()) {
        final keyEvent = event as web.KeyboardEvent;
        if (keyEvent.key == 'Escape') {
          setState(() {
            _langMenuOpen = false;
            _mobileNavOpen = false;
          });
        }
      }
    }).toJS;
    web.window.addEventListener('keydown', _keydownListener);
  }

  void _syncFromLocation() {
    final uri = Uri.tryParse(web.window.location.href);
    var nextLang = _selectedLangId;
    var nextGoal = _selectedGoalId;

    final langParam = uri?.queryParameters['lang']?.trim().toLowerCase();
    if (langParam != null && docsLanguages.any((language) => language.id == langParam)) {
      nextLang = langParam;
    }

    final rawHash = web.window.location.hash.replaceFirst('#', '').trim().toLowerCase();
    if (rawHash.isNotEmpty && allDocsGoals.any((goal) => goal.id == rawHash)) {
      nextGoal = rawHash;
    }

    if (nextLang != _selectedLangId || nextGoal != _selectedGoalId) {
      setState(() {
        _selectedLangId = nextLang;
        _selectedGoalId = nextGoal;
        _copiedKey = null;
      });
    }
  }

  void _updateUrl() {
    if (!kIsWeb) return;
    final pathname = web.window.location.pathname;
    web.window.history.replaceState(
      null,
      '',
      '$pathname?lang=$_selectedLangId#$_selectedGoalId',
    );
  }

  void _toggleLangMenu() {
    setState(() {
      _langMenuOpen = !_langMenuOpen;
      if (_langMenuOpen) {
        _mobileNavOpen = false;
      }
    });
  }

  void _toggleMobileNav() {
    setState(() {
      _mobileNavOpen = !_mobileNavOpen;
      if (_mobileNavOpen) {
        _langMenuOpen = false;
      }
    });
  }

  void _selectLanguage(String langId) {
    final changed = _selectedLangId != langId;
    setState(() {
      _selectedLangId = langId;
      _langMenuOpen = false;
      if (changed) {
        _copiedKey = null;
      }
    });
    if (changed) {
      _updateUrl();
    }
  }

  void _selectGoal(String goalId) {
    final changed = _selectedGoalId != goalId;
    if (!changed && !_langMenuOpen && !_mobileNavOpen) return;
    setState(() {
      _selectedGoalId = goalId;
      _langMenuOpen = false;
      _mobileNavOpen = false;
      if (changed) {
        _copiedKey = null;
      }
    });
    if (changed) {
      _updateUrl();
    }
  }

  void _copySnippet(String key, String code) {
    if (!kIsWeb) return;
    web.window.navigator.clipboard.writeText(code);
    _copyResetTimer?.cancel();
    setState(() {
      _copiedKey = key;
    });
    _copyResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() {
          _copiedKey = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    if (kIsWeb) {
      if (_urlListener != null) {
        web.window.removeEventListener('hashchange', _urlListener);
        web.window.removeEventListener('popstate', _urlListener);
      }
      if (_outsideClickListener != null) {
        web.document.removeEventListener('click', _outsideClickListener);
      }
      if (_keydownListener != null) {
        web.window.removeEventListener('keydown', _keydownListener);
      }
    }
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    final goals = allDocsGoals;
    final activeLanguage = docsLanguages.firstWhere(
      (lang) => lang.id == _selectedLangId,
      orElse: () => docsLanguages.first,
    );
    final activeGoalIndex = goals.indexWhere((g) => g.id == _selectedGoalId);
    final resolvedIndex = activeGoalIndex >= 0 ? activeGoalIndex : 0;
    final activeGoal = goals[resolvedIndex];

    final prevGoal = resolvedIndex > 0 ? goals[resolvedIndex - 1] : null;
    final nextGoal = resolvedIndex + 1 < goals.length ? goals[resolvedIndex + 1] : null;

    final snippet = activeGoal.snippets.isEmpty
        ? null
        : (activeGoal.snippets[activeLanguage.id] ?? activeGoal.snippets.values.first);
    final snippetKey = '${activeGoal.id}-${activeLanguage.id}';
    final isCopied = _copiedKey == snippetKey;
    final fileLabel = '${activeGoal.fileStem}.${activeLanguage.fileExt}';

    return div(classes: 'docs-shell', [
      // Left Sidebar Menu
      aside(
        classes: 'docs-sidebar',
        attributes: {'aria-label': 'Documentation menu'},
        [
          div(classes: 'docs-sidebar-header', [
            div(classes: 'docs-sidebar-title-row', [
              h1(classes: 'docs-sidebar-title', [.text('Docs')]),
              span(
                classes: 'docs-version-badge',
                attributes: {'title': 'Current OpenGolden API version'},
                [.text('v$openGoldenApiVersion')],
              ),
            ]),
            p(classes: 'docs-sidebar-subtitle', [
              .text('Common tasks with the OpenGolden API.'),
            ]),
          ]),

          nav(classes: 'docs-nav', [
            div(classes: 'docs-controls-bar', [
              div(classes: 'docs-nav-lang-item', [
                div(classes: 'docs-lang-dropdown', [
                  button(
                    type: ButtonType.button,
                    classes: 'docs-lang-trigger${_langMenuOpen ? ' docs-lang-trigger-open' : ''}',
                    attributes: {
                      'aria-haspopup': 'listbox',
                      'aria-expanded': _langMenuOpen ? 'true' : 'false',
                      'aria-label': 'Language: ${activeLanguage.name}',
                    },
                    events: {
                      'click': (event) {
                        event.stopPropagation();
                        _toggleLangMenu();
                      },
                    },
                    [
                      span(classes: 'docs-lang-trigger-left', [
                        img(
                          src: activeLanguage.logoPath,
                          alt: '',
                          classes: 'docs-lang-logo',
                        ),
                        span(
                          classes: 'docs-lang-name',
                          [.text(activeLanguage.name)],
                        ),
                      ]),
                      const RawText(
                        '<svg class="docs-lang-chevron" viewBox="0 0 16 16" fill="none" aria-hidden="true">'
                        '<path d="M4 6l4 4 4-4" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>'
                        '</svg>',
                      ),
                    ],
                  ),
                  if (_langMenuOpen)
                    div(
                      classes: 'docs-lang-menu',
                      attributes: {
                        'role': 'listbox',
                        'aria-label': 'Choose language',
                      },
                      [
                        for (final lang in docsLanguages)
                          button(
                            type: ButtonType.button,
                            classes:
                                'docs-lang-option${lang.id == activeLanguage.id ? ' docs-lang-option-active' : ''}',
                            attributes: {
                              'role': 'option',
                              'data-lang-id': lang.id,
                              'aria-selected': lang.id == activeLanguage.id ? 'true' : 'false',
                            },
                            events: {
                              'click': (_) => _selectLanguage(lang.id),
                            },
                            [
                              span(classes: 'docs-lang-option-left', [
                                img(
                                  src: lang.logoPath,
                                  alt: '',
                                  classes: 'docs-lang-logo',
                                ),
                                span(
                                  classes: 'docs-lang-name',
                                  [.text(lang.name)],
                                ),
                              ]),
                              if (lang.id == activeLanguage.id)
                                const RawText(
                                  '<svg class="docs-lang-check" viewBox="0 0 16 16" fill="none" aria-hidden="true">'
                                  '<path d="M3.5 8.5l3 3 6-6.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>'
                                  '</svg>',
                                ),
                            ],
                          ),
                      ],
                    ),
                ]),
              ]),
              button(
                type: ButtonType.button,
                classes: 'docs-mobile-menu-btn${_mobileNavOpen ? ' docs-mobile-menu-btn-open' : ''}',
                attributes: {
                  'aria-expanded': _mobileNavOpen ? 'true' : 'false',
                  'aria-controls': 'docs-nav-groups',
                  'aria-label': 'Toggle documentation topics',
                },
                events: {
                  'click': (event) {
                    event.stopPropagation();
                    _toggleMobileNav();
                  },
                },
                [
                  span(classes: 'docs-mobile-menu-left', [
                    const RawText(
                      '<svg class="docs-mobile-menu-icon" viewBox="0 0 16 16" fill="none" aria-hidden="true">'
                      '<path d="M2.5 4h11M2.5 8h11M2.5 12h7.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>'
                      '</svg>',
                    ),
                    span(
                      classes: 'docs-mobile-menu-label',
                      [.text(activeGoal.menuLabel)],
                    ),
                  ]),
                  const RawText(
                    '<svg class="docs-lang-chevron" viewBox="0 0 16 16" fill="none" aria-hidden="true">'
                    '<path d="M4 6l4 4 4-4" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>'
                    '</svg>',
                  ),
                ],
              ),
            ]),
            div(
              id: 'docs-nav-groups',
              classes: 'docs-nav-groups${_mobileNavOpen ? ' docs-nav-groups-open' : ''}',
              [
                for (final group in docsGoalGroups)
                  div(classes: 'docs-nav-group', [
                    if (group.title case final groupTitle?) h2(classes: 'docs-nav-group-title', [.text(groupTitle)]),
                    ul(classes: 'docs-nav-list', [
                      for (final goal in group.goals)
                        li([
                          button(
                            type: ButtonType.button,
                            classes: 'docs-nav-item${goal.id == activeGoal.id ? ' docs-nav-item-active' : ''}',
                            attributes: {
                              'data-goal-id': goal.id,
                              if (goal.id == activeGoal.id) 'aria-current': 'page',
                            },
                            events: {'click': (_) => _selectGoal(goal.id)},
                            [.text(goal.menuLabel)],
                          ),
                        ]),
                    ]),
                  ]),
              ],
            ),
          ]),
        ],
      ),

      // Right Content Column: Active Goal Guide
      div(classes: 'docs-content', [
        article(classes: 'docs-article', [
          div(classes: 'docs-article-header', [
            h2(classes: 'docs-article-title', [.text(activeGoal.title)]),
            p(classes: 'docs-article-summary', [.text(activeGoal.summary)]),
          ]),

          // Optional prose body (e.g. Introduction)
          if (activeGoal.paragraphs.isNotEmpty)
            div(classes: 'docs-prose', [
              for (final paragraph in activeGoal.paragraphs) p([.text(paragraph)]),
            ]),

          // Platform golden screenshotting tools
          if (activeGoal.platformTools.isNotEmpty)
            div(classes: 'docs-tools', [
              h3(classes: 'docs-tools-title', [.text('Golden screenshotting tools by platform')]),
              ul(classes: 'docs-tools-list', [
                for (final item in activeGoal.platformTools)
                  li(classes: 'docs-tools-row', [
                    span(classes: 'docs-tools-platform', [
                      img(
                        src: item.logoPath,
                        alt: '',
                        classes: 'docs-tools-logo',
                      ),
                      span([.text(item.platform)]),
                    ]),
                    a(
                      href: item.url,
                      target: Target.blank,
                      attributes: {'rel': 'noopener noreferrer'},
                      classes: 'docs-tools-link',
                      [
                        span([.text(item.toolName)]),
                        span(
                          classes: 'docs-tools-arrow',
                          attributes: {'aria-hidden': 'true'},
                          [.text('↗')],
                        ),
                      ],
                    ),
                  ]),
              ]),
            ]),

          // Optional closing prose (e.g. language dropdown guidance)
          if (activeGoal.closingParagraphs.isNotEmpty)
            div(classes: 'docs-prose', [
              for (final paragraph in activeGoal.closingParagraphs) p([.text(paragraph)]),
            ]),

          // Syntax-highlighted Code Panel
          if (snippet != null)
            div(classes: 'code-panel', [
              div(classes: 'code-panel-bar', [
                span(classes: 'code-file-label', [.text(fileLabel)]),
                button(
                  type: ButtonType.button,
                  classes: 'code-copy-btn${isCopied ? ' code-copy-btn-copied' : ''}',
                  events: {'click': (_) => _copySnippet(snippetKey, snippet)},
                  [.text(isCopied ? 'Copied' : 'Copy')],
                ),
              ]),
              pre(classes: 'code-pre', [
                code(
                  classes: 'code-block language-${activeLanguage.syntax.name}',
                  SyntaxHighlighter.highlight(snippet, activeLanguage.syntax),
                ),
              ]),
            ]),

          // Key API Notes
          if (activeGoal.notes.isNotEmpty)
            div(classes: 'docs-notes', [
              h3(classes: 'docs-notes-title', [.text('Key details')]),
              ul(classes: 'docs-notes-list', [
                for (final note in activeGoal.notes) li([.text(note)]),
              ]),
            ]),

          // Prev / Next Goal Navigation
          div(classes: 'docs-pager', [
            if (prevGoal != null)
              button(
                type: ButtonType.button,
                classes: 'docs-pager-btn docs-pager-prev',
                events: {'click': (_) => _selectGoal(prevGoal.id)},
                [
                  span(classes: 'docs-pager-label', [.text('Previous')]),
                  span(classes: 'docs-pager-title', [
                    .text(prevGoal.menuLabel),
                  ]),
                ],
              )
            else
              div(classes: 'docs-pager-spacer', []),
            if (nextGoal != null)
              button(
                type: ButtonType.button,
                classes: 'docs-pager-btn docs-pager-next',
                events: {'click': (_) => _selectGoal(nextGoal.id)},
                [
                  span(classes: 'docs-pager-label', [.text('Next')]),
                  span(classes: 'docs-pager-title', [
                    .text(nextGoal.menuLabel),
                  ]),
                ],
              ),
          ]),
        ]),
      ]),
    ]);
  }
}
