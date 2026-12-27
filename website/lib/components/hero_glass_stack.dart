import 'package:universal_web/js_interop.dart';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

import 'glass_scene_pane.dart';

/// Interactive 3-layer hero glass pane stack that smoothly rotates upward in 3D
/// as the user scrolls past the hero, simulating physical eye-level perspective.
@client
class HeroGlassStack extends StatefulComponent {
  const HeroGlassStack({super.key});

  @override
  State<HeroGlassStack> createState() => _HeroGlassStackState();
}

class _HeroGlassStackState extends State<HeroGlassStack> {
  static const _stageId = 'hero-glass-stage';

  JSFunction? _scrollListener;
  JSFunction? _resizeListener;
  bool _rafScheduled = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;

    // Respect user reduced-motion preference.
    if (web.window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      return;
    }

    _scrollListener = ((web.Event _) => _scheduleUpdate()).toJS;
    _resizeListener = ((web.Event _) => _scheduleUpdate()).toJS;

    web.window.addEventListener('scroll', _scrollListener);
    web.window.addEventListener('resize', _resizeListener);

    // Sync initial transform in case the page loads already scrolled.
    _scheduleUpdate();
  }

  void _scheduleUpdate() {
    if (_rafScheduled) return;
    _rafScheduled = true;
    web.window.requestAnimationFrame(
      ((JSNumber _) {
        _rafScheduled = false;
        _updatePerspective();
      }).toJS,
    );
  }

  void _updatePerspective() {
    final el = web.document.getElementById(_stageId);
    if (el == null) return;

    final htmlEl = el as web.HTMLElement;
    final rect = htmlEl.getBoundingClientRect();
    final scrollY = web.window.scrollY;

    // Resting top position of the glass stack relative to the document top.
    final restTop = rect.top + scrollY;
    final travelDistance = (restTop + rect.height * 0.55).clamp(480.0, 2000.0);
    final t = (scrollY / travelDistance).clamp(0.0, 1.0);

    // Subtle S-curve feel while staying directly tied to scroll position.
    final eased = t * (1.15 - 0.15 * t);

    // Rotate upward from resting 58deg (looking down onto the panes) through
    // 90deg (edge-on at eye level) to 104deg (slightly looking up from below).
    final tiltDeg = 58.0 + eased * 46.0;

    // Shift perspective vanishing point downward as the stack rises above eye level.
    final originYPercent = 42.0 + eased * 112.0;

    // Keep equal vertical spacing between all 3 slabs, tightening very slightly
    // as the stack pitches toward edge-on. Use a tighter spread on mobile.
    final isMobile = web.window.innerWidth <= 720;
    final spreadPx = isMobile ? (65.6 - eased * 9.4) : (126.0 - eased * 14.0);

    htmlEl.style.setProperty('--hero-tilt', '${tiltDeg.toStringAsFixed(2)}deg');
    htmlEl.style.setProperty(
      '--hero-origin-y',
      '${originYPercent.toStringAsFixed(2)}%',
    );
    htmlEl.style.setProperty(
      '--hero-spread',
      '${spreadPx.toStringAsFixed(2)}px',
    );
  }

  @override
  void dispose() {
    if (kIsWeb) {
      if (_scrollListener != null) {
        web.window.removeEventListener('scroll', _scrollListener);
      }
      if (_resizeListener != null) {
        web.window.removeEventListener('resize', _resizeListener);
      }
    }
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    return div(id: _stageId, classes: 'multipane-stage hero-stack-stage', [
      div(classes: 'multipane-stack', [
        // Bottom pane: 3 real login screenshots
        const GlassSlab3D(
          classes: 'hero-slab-bottom',
          child: GoldenScreenshotsGrid(),
        ),
        // Middle pane: 3 screen-level golden boundaries
        const GlassSlab3D(
          classes: 'hero-slab-middle',
          child: ScreenBoundsOverlaySvg(),
        ),
        // Top pane: pixel-accurate UI element bounds matching all 3 screenshots
        const GlassSlab3D(
          classes: 'hero-slab-top',
          child: ElementBoundsOverlaySvg(
            filterId: 'hero-element-bounds',
            includeScreenFrames: true,
            includeIcons: true,
          ),
        ),
      ]),
    ]);
  }
}
