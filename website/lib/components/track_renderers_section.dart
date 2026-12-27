import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'glass_scene_pane.dart';

class TrackRenderersSection extends StatelessComponent {
  const TrackRenderersSection({super.key});

  @override
  Component build(BuildContext context) {
    return section(id: 'track-renderers', classes: 'renderers-section', [
      div(classes: 'renderers-stack', [
        // Top row: horizontally centered Mac mini + copy vertically centered ~100px to its right
        div(classes: 'renderers-mac-row', [
          div(classes: 'mac-mini-stage', [
            img(
              src: '/images/mac-mini-top.png',
              alt: 'Top-down view of a silver Mac mini renderer host',
              classes: 'mac-mini-img',
            ),
          ]),
          div(classes: 'renderers-copy', [
            h2(classes: 'section-title', [.text('Track Renderers')]),
            p(classes: 'section-subtitle', [
              .text(
                'Quickly identify failures due to different OSes, OS versions, and framework versions.',
              ),
            ]),
          ]),
        ]),

        // Energy rope connecting Mac mini bottom rim directly to orange glass pane top rim
        const _VerticalEnergyRopeSvg(),

        div(classes: 'renderers-pane-wrap', [
          const FlatGlassScenePane(glowingPerimeter: true),
        ]),
      ]),
    ]);
  }
}

/// Slender, gently swaying textured orange-amber energy rope running from the
/// bottom of the Mac mini down to the top perimeter of the glass pane, with
/// subtle energy focus leaving the Mac mini and tiny dispersion at the glass edge.
class _VerticalEnergyRopeSvg extends StatelessComponent {
  const _VerticalEnergyRopeSvg();

  @override
  Component build(BuildContext context) {
    return div(classes: 'energy-rope-wrap', [
      RawText('''
<svg class="energy-rope-svg energy-animated" viewBox="0 0 180 160" preserveAspectRatio="none" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="rope-aura" filterUnits="userSpaceOnUse" x="-40" y="-40" width="260" height="240" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="6.5"/>
    </filter>
    <filter id="rope-fan-blur" filterUnits="userSpaceOnUse" x="-40" y="-40" width="260" height="240" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="4.5"/>
    </filter>
    <filter id="rope-glow" filterUnits="userSpaceOnUse" x="-30" y="-30" width="240" height="220" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="2.0" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>

    <!-- Soft feathered radial glows for top (Mac mini) & bottom (glass pane) fan-outs -->
    <radialGradient id="rope-fan-top-fill" cx="90" cy="0" r="52" fx="90" fy="0" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF2D4" stop-opacity="0.62"/>
      <stop offset="32%" stop-color="#FF9B38" stop-opacity="0.34"/>
      <stop offset="72%" stop-color="#FF6B14" stop-opacity="0.1"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="rope-fan-bot-fill" cx="90" cy="160" r="64" fx="90" fy="160" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF5DE" stop-opacity="0.72"/>
      <stop offset="28%" stop-color="#FFA340" stop-opacity="0.4"/>
      <stop offset="68%" stop-color="#FF6B14" stop-opacity="0.12"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>

    <!-- Edge-fading strokes so delicate fan-out wisps melt seamlessly into the rim -->
    <radialGradient id="rope-fan-top-wisp" cx="90" cy="16" r="50" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFE7BC" stop-opacity="0.88"/>
      <stop offset="52%" stop-color="#FF9E3D" stop-opacity="0.52"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="rope-fan-bot-wisp" cx="90" cy="144" r="62" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFECD0" stop-opacity="0.92"/>
      <stop offset="48%" stop-color="#FFA242" stop-opacity="0.58"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>

    <radialGradient id="rope-contact-top" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="#FFF4DA" stop-opacity="0.82"/>
      <stop offset="44%" stop-color="#FF9B38" stop-opacity="0.42"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="rope-contact-bot" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="#FFF7E4" stop-opacity="0.98"/>
      <stop offset="38%" stop-color="#FFA03E" stop-opacity="0.58"/>
      <stop offset="100%" stop-color="#FF6B14" stop-opacity="0"/>
    </radialGradient>
  </defs>

  <!-- Soft outer orange energy aura along the swaying rope -->
  <g class="energy-flicker-aura" filter="url(#rope-aura)" stroke="#FF6B14" stroke-linecap="round">
    <path d="M 90 0 C 86 34, 77 56, 85 84 C 94 112, 97 134, 90 160" stroke-width="9.5" stroke-opacity="0.48"/>
  </g>

  <!-- Feathered concave energy fan-in at Mac mini rim & fan-out at glass pane rim
       anchored directly to the exact main-rope centerline at y=38 (x=83.9) and y=127 (x=93.8) -->
  <g class="energy-flicker-fan" filter="url(#rope-fan-blur)">
    <path d="M 42 0 C 66 2, 84 12, 82.8 37.8 L 85.1 37.8 C 89.2 13, 114 2, 138 0 Z" fill="url(#rope-fan-top-fill)"/>
    <path d="M 92.6 127.2 C 91.5 146, 66 157, 28 160 L 152 160 C 118 157, 97.5 145, 94.9 127.2 Z" fill="url(#rope-fan-bot-fill)"/>
  </g>

  <!-- Delicate multi-filament energy fan wisps peeling tangentially from the exact rope centerline -->
  <g class="energy-flicker-fan" filter="url(#rope-glow)" stroke-linecap="round">
    <!-- Top gather wisps (Mac mini rim -> exact centerline points on seg 1) -->
    <g stroke="url(#rope-fan-top-wisp)">
      <!-- Wide outer wisps -> join tangentially at t=0.18 (87.48, 17.30) -->
      <path d="M 48 0 C 68 1, 88.6 5.0, 87.48 17.30" stroke-width="0.6"/>
      <path d="M 132 0 C 112 1, 90.6 5.0, 87.48 17.30" stroke-width="0.6"/>
      <!-- Mid wisps -> join tangentially at t=0.26 (86.25, 24.40) -->
      <path d="M 62 0 C 75 4, 87.9 12.2, 86.25 24.40" stroke-width="0.8"/>
      <path d="M 118 0 C 105 4, 88.9 12.2, 86.25 24.40" stroke-width="0.8"/>
      <!-- Inner wisps -> join tangentially at t=0.34 (85.05, 31.23) -->
      <path d="M 76 0 C 82 7, 86.8 19.5, 85.05 31.23" stroke-width="0.95"/>
      <path d="M 104 0 C 98 7, 87.4 19.5, 85.05 31.23" stroke-width="0.95"/>
    </g>
    <!-- Bottom dispersion wisps (exact centerline points on seg 2 -> glass pane rim) -->
    <g stroke="url(#rope-fan-bot-wisp)">
      <!-- Wide outer wisps <- peel tangentially from t=0.74 (93.50, 140.36) -->
      <path d="M 93.50 140.36 C 92.6 150.7, 66 158, 32 160" stroke-width="0.65"/>
      <path d="M 93.50 140.36 C 93.0 150.7, 118 158, 148 160" stroke-width="0.65"/>
      <!-- Mid wisps <- peel tangentially from t=0.65 (93.85, 133.74) -->
      <path d="M 93.85 133.74 C 93.6 144.0, 74 156, 52 160" stroke-width="0.85"/>
      <path d="M 93.85 133.74 C 93.9 144.0, 112 156, 128 160" stroke-width="0.85"/>
      <!-- Inner wisps <- peel tangentially from t=0.56 (93.77, 127.15) -->
      <path d="M 93.77 127.15 C 94.2 137.4, 83 153, 70 160" stroke-width="1.0"/>
      <path d="M 93.77 127.15 C 94.2 137.4, 101 153, 110 160" stroke-width="1.0"/>
    </g>
  </g>

  <!-- Primary gently swaying slender textured energy rope -->
  <g filter="url(#rope-glow)" stroke-linecap="round">
    <path class="energy-flicker-rope-main" d="M 90 0 C 86 34, 77 56, 85 84 C 94 112, 97 134, 90 160" stroke="#FF9B3A" stroke-width="2.8"/>
    <!-- Intertwined fine texture filament 1 -->
    <path class="energy-flicker-micro-1" d="M 89 0 C 92 34, 74 58, 87 86 C 98 112, 93 136, 90 160" stroke="#FFC97C" stroke-width="1.2" stroke-opacity="0.86"/>
    <!-- Intertwined fine texture filament 2 -->
    <path class="energy-flicker-micro-2" d="M 91 0 C 82 33, 81 57, 83 85 C 90 112, 100 135, 90 160" stroke="#FF8524" stroke-width="1.1" stroke-opacity="0.76"/>
  </g>

  <!-- Hot incandescent core thread -->
  <path class="energy-flicker-core-rope" d="M 90 0 C 86 34, 77 56, 85 84 C 94 112, 97 134, 90 160" stroke="#FFF4DF" stroke-width="1.2" stroke-opacity="0.94" stroke-linecap="round"/>

  <!-- Luminous horizon contact blooms at both endpoints -->
  <ellipse class="energy-flicker-fan" cx="90" cy="0" rx="30" ry="4.5" fill="url(#rope-contact-top)"/>
  <ellipse class="energy-flicker-fan" cx="90" cy="160" rx="40" ry="6" fill="url(#rope-contact-bot)"/>
</svg>
'''),
    ]);
  }
}
