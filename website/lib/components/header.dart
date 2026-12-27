import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

@client
class Header extends StatefulComponent {
  const Header({super.key});

  @override
  State<Header> createState() => _HeaderState();
}

class _HeaderState extends State<Header> {
  bool _mobileMenuOpen = false;
  JSFunction? _outsideClickListener;
  JSFunction? _keydownListener;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;

    _outsideClickListener = ((web.Event event) {
      if (!_mobileMenuOpen) return;
      final target = event.target;
      if (target != null && target.isA<web.Element>()) {
        final element = target as web.Element;
        if (element.closest('.site-header') != null) {
          return;
        }
      }
      setState(() {
        _mobileMenuOpen = false;
      });
    }).toJS;
    web.document.addEventListener('click', _outsideClickListener);

    _keydownListener = ((web.Event event) {
      if (!_mobileMenuOpen) return;
      if (event.isA<web.KeyboardEvent>()) {
        final keyEvent = event as web.KeyboardEvent;
        if (keyEvent.key == 'Escape') {
          setState(() {
            _mobileMenuOpen = false;
          });
        }
      }
    }).toJS;
    web.window.addEventListener('keydown', _keydownListener);
  }

  void _toggleMobileMenu() {
    setState(() {
      _mobileMenuOpen = !_mobileMenuOpen;
    });
  }

  void _closeMobileMenu() {
    if (!_mobileMenuOpen) return;
    setState(() {
      _mobileMenuOpen = false;
    });
  }

  @override
  void dispose() {
    if (kIsWeb) {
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
    return header(classes: 'site-header', [
      div(classes: 'site-header-inner', [
        a(
          href: '/',
          classes: 'brand-link',
          events: {'click': (_) => _closeMobileMenu()},
          [
            img(
              src: '/images/opengolden-logo.svg',
              alt: 'OpenGolden',
              classes: 'brand-mark',
            ),
            span([
              .text('Open'),
              span(classes: 'brand-wordmark-gold', [.text('Golden')]),
            ]),
          ],
        ),
        nav(classes: 'nav-links', [
          a(href: '/#why-opengolden', [.text('Why OpenGolden')]),
          a(href: '/#packages', [.text('Supported Platforms')]),
          a(href: '/get-started', [.text('Get Started')]),
          a(href: '/docs', [.text('Docs')]),
        ]),
        div(classes: 'nav-actions', [
          a(
            href: 'https://github.com/sponsors/matthew-carroll',
            target: Target.blank,
            attributes: {'rel': 'noopener noreferrer'},
            classes: 'nav-sponsor-btn',
            [.text('Sponsor')],
          ),
          button(
            type: ButtonType.button,
            classes: 'nav-mobile-toggle${_mobileMenuOpen ? ' nav-mobile-toggle-open' : ''}',
            attributes: {
              'aria-expanded': _mobileMenuOpen ? 'true' : 'false',
              'aria-controls': 'mobile-nav-drawer',
              'aria-label': _mobileMenuOpen ? 'Close navigation menu' : 'Open navigation menu',
            },
            events: {
              'click': (event) {
                event.stopPropagation();
                _toggleMobileMenu();
              },
            },
            [
              const RawText(
                '<svg class="nav-mobile-icon nav-mobile-icon-menu" viewBox="0 0 20 20" fill="none" aria-hidden="true">'
                '<path d="M3.5 5.5h13M3.5 10h13M3.5 14.5h13" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>'
                '</svg>'
                '<svg class="nav-mobile-icon nav-mobile-icon-close" viewBox="0 0 20 20" fill="none" aria-hidden="true">'
                '<path d="M5 5l10 10M15 5L5 15" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>'
                '</svg>',
              ),
            ],
          ),
        ]),
      ]),
      if (_mobileMenuOpen)
        nav(
          id: 'mobile-nav-drawer',
          classes: 'mobile-nav-drawer',
          attributes: {'aria-label': 'Mobile navigation'},
          [
            a(
              href: '/#why-opengolden',
              events: {'click': (_) => _closeMobileMenu()},
              [.text('Why OpenGolden')],
            ),
            a(
              href: '/#packages',
              events: {'click': (_) => _closeMobileMenu()},
              [.text('Supported Platforms')],
            ),
            a(
              href: '/get-started',
              events: {'click': (_) => _closeMobileMenu()},
              [.text('Get Started')],
            ),
            a(
              href: '/docs',
              events: {'click': (_) => _closeMobileMenu()},
              [.text('Docs')],
            ),
          ],
        ),
    ]);
  }
}
