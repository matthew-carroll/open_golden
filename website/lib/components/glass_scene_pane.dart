import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Renders the three canonical OpenGolden login screenshots side-by-side
/// inside a 1090x484 aspect ratio grid.
class GoldenScreenshotsGrid extends StatelessComponent {
  const GoldenScreenshotsGrid({super.key});

  @override
  Component build(BuildContext context) {
    return div(classes: 'golden-screens-grid', [
      img(
        src: '/images/screen-ios-light.png',
        alt: 'iOS Light Default login screen golden',
        classes: 'golden-screen-img',
      ),
      img(
        src: '/images/screen-ios-dark.png',
        alt: 'iOS Dark Default login screen golden',
        classes: 'golden-screen-img',
      ),
      img(
        src: '/images/screen-android-error.png',
        alt: 'Android Light Error login screen golden',
        classes: 'golden-screen-img',
      ),
    ]);
  }
}

/// Flat glare-free optical glass pane holding all three golden screenshots.
class FlatGlassScenePane extends StatelessComponent {
  const FlatGlassScenePane({
    this.glowingPerimeter = false,
    this.strandEntryAccent = false,
    super.key,
  });

  final bool glowingPerimeter;
  final bool strandEntryAccent;

  @override
  Component build(BuildContext context) {
    final classList = [
      'glass-pane-flat',
      if (glowingPerimeter) 'glass-pane-energy-rim',
      if (strandEntryAccent) 'glass-pane-strand-entry',
    ].join(' ');

    return div(classes: classList, [
      const GoldenScreenshotsGrid(),
    ]);
  }
}

/// True 3D optical glass slab with extruded front, rear, left, right, and
/// underside thickness faces so the pane retains crisp machined thickness
/// even when rotated edge-on through 90 degrees.
class GlassSlab3D extends StatelessComponent {
  const GlassSlab3D({
    required this.classes,
    required this.child,
    super.key,
  });

  final String classes;
  final Component child;

  @override
  Component build(BuildContext context) {
    return div(classes: 'glass-slab $classes', [
      div(classes: 'glass-slab-surface', [child]),
      div(classes: 'glass-edge glass-edge-front', []),
      div(classes: 'glass-edge glass-edge-rear', []),
      div(classes: 'glass-edge glass-edge-left', []),
      div(classes: 'glass-edge glass-edge-right', []),
      div(classes: 'glass-slab-underside', []),
    ]);
  }
}

/// Renders the 3 screen-level bounding boxes aligned with the 3 screenshots
/// in the 1090x484 coordinate space (used in the Hero middle glass pane).
class ScreenBoundsOverlaySvg extends StatelessComponent {
  const ScreenBoundsOverlaySvg({super.key});

  @override
  Component build(BuildContext context) {
    return RawText('''
<svg class="bounds-overlay-svg" viewBox="0 0 1090 484" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="hero-screen-glow" x="-8%" y="-8%" width="116%" height="116%" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="2.5" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
  </defs>
  <g filter="url(#hero-screen-glow)" stroke="#E5B979" stroke-width="1.8" stroke-opacity="0.78">
    <rect x="2" y="2" width="336" height="480" rx="5"/>
    <rect x="377" y="2" width="336" height="480" rx="5"/>
    <rect x="752" y="2" width="336" height="480" rx="5"/>
  </g>
</svg>
''');
  }
}

/// Pixel-exact UI element bounding box data derived from the real 340x484
/// login screenshots (`screen-ios-light.png`, `screen-ios-dark.png`,
/// `screen-android-error.png`).
class _UiRect {
  const _UiRect(this.x, this.y, this.w, this.h, [this.rx = 5]);

  final double x;
  final double y;
  final double w;
  final double h;
  final double rx;
}

/// Default login screen elements (Screens 1 & 2): every text label, text field,
/// button, divider label, and footer link.
const _defaultScreenRects = <_UiRect>[
  // Welcome back
  _UiRect(21, 108, 142, 24, 4),
  // Sign in to your workspace
  _UiRect(21, 134, 158, 20, 4),
  // Email label
  _UiRect(22, 167, 38, 17, 3),
  // Email text field
  _UiRect(23, 185, 294, 42, 8),
  // Password label
  _UiRect(22, 235, 62, 17, 3),
  // Password text field
  _UiRect(23, 253, 294, 42, 8),
  // Sign In button
  _UiRect(23, 309, 294, 44, 8),
  // "or" label
  _UiRect(160, 365, 20, 16, 3),
  // Continue with Passkey button
  _UiRect(23, 390, 294, 42, 8),
  // Need an account? Sign up
  _UiRect(93, 444, 154, 20, 4),
];

/// Error login screen elements (Screen 3): includes the error alert banner
/// and omits the Passkey button.
const _errorScreenRects = <_UiRect>[
  // Welcome back
  _UiRect(21, 108, 142, 24, 4),
  // Sign in to your workspace
  _UiRect(21, 134, 158, 20, 4),
  // Incorrect email or password. alert
  _UiRect(23, 167, 294, 39, 8),
  // Email label
  _UiRect(22, 216, 38, 17, 3),
  // Email text field
  _UiRect(23, 234, 294, 42, 8),
  // Password label
  _UiRect(22, 284, 62, 17, 3),
  // Password text field
  _UiRect(23, 302, 294, 42, 8),
  // Sign In button
  _UiRect(23, 358, 294, 44, 8),
  // Forgot password? Reset it
  _UiRect(94, 444, 152, 20, 4),
];

/// Renders empty, hollow glowing UI element rectangles aligned pixel-accurately
/// over all 3 login screenshots (viewBox 1090x484).
class ElementBoundsOverlaySvg extends StatelessComponent {
  const ElementBoundsOverlaySvg({
    required this.filterId,
    this.includeScreenFrames = false,
    this.includeIcons = false,
    this.energyMode = false,
    super.key,
  });

  final String filterId;
  final bool includeScreenFrames;
  final bool includeIcons;
  final bool energyMode;

  @override
  Component build(BuildContext context) {
    final offsets = <double>[0, 375, 750];
    final rectGroups = <List<_UiRect>>[
      _defaultScreenRects,
      _defaultScreenRects,
      _errorScreenRects,
    ];

    final buffer = StringBuffer();
    for (var i = 0; i < 3; i++) {
      final ox = offsets[i];
      if (includeScreenFrames) {
        buffer.writeln(
          '<rect x="${ox + 2}" y="2" width="336" height="480" rx="5" stroke-opacity="0.45"/>',
        );
      }
      if (includeIcons) {
        buffer.writeln(
          '<rect x="${ox + 24}" y="52" width="42" height="42" rx="9"/>',
        );
      }
      for (final r in rectGroups[i]) {
        buffer.writeln(
          '<rect x="${ox + r.x}" y="${r.y}" width="${r.w}" height="${r.h}" rx="${r.rx}"/>',
        );
      }
    }

    if (energyMode) {
      // Luminous incandescent orange-amber energy rectangles (Section 3)
      return RawText('''
<svg class="bounds-overlay-svg energy-animated" viewBox="0 0 1090 484" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="$filterId-outer" x="-15%" y="-15%" width="130%" height="130%" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="6.5" result="blur"/>
    </filter>
    <filter id="$filterId-inner" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="2.0" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
  </defs>
  <g filter="url(#$filterId-outer)" stroke="#FF6B14" stroke-width="5.5" stroke-opacity="0.58">
    ${buffer.toString()}
  </g>
  <g filter="url(#$filterId-inner)" stroke="#FFA244" stroke-width="2.3" stroke-opacity="0.96">
    ${buffer.toString()}
  </g>
  <g stroke="#FFF1D6" stroke-width="1.0" stroke-opacity="0.88">
    ${buffer.toString()}
  </g>
</svg>
''');
    }

    // Refined thin warm golden-amber wireframe bounds (Hero top pane)
    return RawText('''
<svg class="bounds-overlay-svg" viewBox="0 0 1090 484" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="$filterId" x="-8%" y="-8%" width="116%" height="116%" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="2.0" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
  </defs>
  <g filter="url(#$filterId)" stroke="#E7C286" stroke-width="1.6" stroke-opacity="0.78">
    ${buffer.toString()}
  </g>
</svg>
''');
  }
}
