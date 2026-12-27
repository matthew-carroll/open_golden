import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'glass_scene_pane.dart';

class CombineSceneSection extends StatelessComponent {
  const CombineSceneSection({super.key});

  @override
  Component build(BuildContext context) {
    return section(id: 'why-opengolden', classes: 'combine-section', [
      div(classes: 'combine-layout', [
        // Background decorative Loki-style thin orange-amber energy strands
        // One strand originates behind each left screenshot, converges near
        // horizontal center behind the text, and enters the right glass pane.
        const _EnergyStrandsSvg(),
        // Vertical energy strands for stacked tablet/mobile layout
        const _MobileEnergyStrandsSvg(),

        // Left: 3 raw unframed screenshots with varied rotations and offsets
        div(classes: 'chaos-cluster', [
          img(
            src: '/images/screen-ios-light.png',
            alt: 'Scattered iOS Light golden screenshot',
            classes: 'chaos-shot chaos-shot-1',
          ),
          img(
            src: '/images/screen-ios-dark.png',
            alt: 'Scattered iOS Dark golden screenshot',
            classes: 'chaos-shot chaos-shot-2',
          ),
          img(
            src: '/images/screen-android-error.png',
            alt: 'Scattered Android Error golden screenshot',
            classes: 'chaos-shot chaos-shot-3',
          ),
        ]),

        // Center: Title and description
        div(classes: 'combine-copy', [
          h2(classes: 'section-title', [
            .text('Reduce golden file chaos.'),
          ]),
          p(classes: 'section-subtitle', [
            .text(
              'Cut your golden file count by 10x by grouping related goldens into a single scene.',
            ),
          ]),
        ]),

        // Right: Single organized glare-free glass pane with all 3 screenshots
        div(classes: 'combine-pane-wrap', [
          const FlatGlassScenePane(strandEntryAccent: true),
        ]),
      ]),
    ]);
  }
}

class _EnergyStrandsSvg extends StatelessComponent {
  const _EnergyStrandsSvg();

  @override
  Component build(BuildContext context) {
    return RawText('''
<svg class="combine-strands-svg energy-animated" viewBox="0 0 1400 620" preserveAspectRatio="none" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="strand-aura" filterUnits="userSpaceOnUse" x="-60" y="-60" width="1520" height="740" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="5.5"/>
    </filter>
    <filter id="strand-glow" filterUnits="userSpaceOnUse" x="-40" y="-40" width="1480" height="700" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="1.6" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
    <linearGradient id="strand-grad-top" x1="110" y1="112" x2="960" y2="310" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9738" stop-opacity="0.9"/>
      <stop offset="70%" stop-color="#FFB963" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF0D0" stop-opacity="1"/>
    </linearGradient>
    <linearGradient id="strand-grad-mid" x1="295" y1="305" x2="960" y2="310" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9A3E" stop-opacity="0.92"/>
      <stop offset="72%" stop-color="#FFC170" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF2D6" stop-opacity="1"/>
    </linearGradient>
    <linearGradient id="strand-grad-bot" x1="125" y1="510" x2="960" y2="310" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9738" stop-opacity="0.9"/>
      <stop offset="70%" stop-color="#FFB963" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF0D0" stop-opacity="1"/>
    </linearGradient>
  </defs>

  <!-- Soft outer orange energy aura -->
  <g class="energy-flicker-aura" filter="url(#strand-aura)" stroke="#FF6B14" stroke-width="6.5" stroke-opacity="0.38" stroke-linecap="round">
    <path d="M 110 112 C 320 112, 470 286, 695 307 C 810 315, 895 309, 980 310"/>
    <path d="M 295 305 C 430 309, 550 309, 700 310 C 815 311, 898 310, 980 310"/>
    <path d="M 125 510 C 330 510, 475 334, 695 313 C 810 305, 895 311, 980 310"/>
  </g>

  <!-- Primary thin luminous amber filaments -->
  <g filter="url(#strand-glow)" stroke-linecap="round">
    <path class="energy-flicker-strand-1" d="M 110 112 C 320 112, 470 286, 695 307 C 810 315, 895 309, 980 310" stroke="url(#strand-grad-top)" stroke-width="1.65"/>
    <path class="energy-flicker-strand-2" d="M 295 305 C 430 309, 550 309, 700 310 C 815 311, 898 310, 980 310" stroke="url(#strand-grad-mid)" stroke-width="1.65"/>
    <path class="energy-flicker-strand-3" d="M 125 510 C 330 510, 475 334, 695 313 C 810 305, 895 311, 980 310" stroke="url(#strand-grad-bot)" stroke-width="1.65"/>
  </g>

  <!-- Subtle companion micro-filaments for organic Loki energy texture -->
  <g stroke="#FFB35C" stroke-width="0.75" stroke-opacity="0.48" stroke-linecap="round">
    <path class="energy-flicker-micro-1" d="M 140 120 C 340 130, 485 292, 704 308 C 816 313, 900 307, 980 309"/>
    <path class="energy-flicker-micro-2" d="M 315 309 C 445 303, 565 315, 705 310 C 820 307, 902 312, 980 311"/>
    <path class="energy-flicker-micro-3" d="M 152 500 C 348 492, 488 328, 704 312 C 816 307, 900 313, 980 311"/>
  </g>

  <!-- Hot incandescent white-gold core threads -->
  <g stroke="#FFF4DF" stroke-width="0.85" stroke-opacity="0.88" stroke-linecap="round">
    <path class="energy-flicker-core-1" d="M 165 124 C 350 138, 490 288, 697 307 C 810 315, 895 309, 980 310"/>
    <path class="energy-flicker-core-2" d="M 325 306 C 450 309, 565 309, 700 310 C 815 311, 898 310, 980 310"/>
    <path class="energy-flicker-core-3" d="M 175 496 C 358 482, 490 332, 697 313 C 810 305, 895 311, 980 310"/>
  </g>
</svg>
''');
  }
}

class _MobileEnergyStrandsSvg extends StatelessComponent {
  const _MobileEnergyStrandsSvg();

  @override
  Component build(BuildContext context) {
    return RawText('''
<svg class="combine-strands-svg-mobile energy-animated" viewBox="0 0 400 900" preserveAspectRatio="none" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
  <defs>
    <filter id="mobile-strand-aura" filterUnits="userSpaceOnUse" x="-40" y="-40" width="480" height="980" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="5.5"/>
    </filter>
    <filter id="mobile-strand-glow" filterUnits="userSpaceOnUse" x="-30" y="-30" width="460" height="960" color-interpolation-filters="sRGB">
      <feGaussianBlur stdDeviation="1.6" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
    <linearGradient id="mobile-strand-grad-1" x1="115" y1="110" x2="200" y2="760" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9738" stop-opacity="0.9"/>
      <stop offset="72%" stop-color="#FFB963" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF0D0" stop-opacity="1"/>
    </linearGradient>
    <linearGradient id="mobile-strand-grad-2" x1="285" y1="210" x2="200" y2="760" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9A3E" stop-opacity="0.92"/>
      <stop offset="72%" stop-color="#FFC170" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF2D6" stop-opacity="1"/>
    </linearGradient>
    <linearGradient id="mobile-strand-grad-3" x1="130" y1="320" x2="200" y2="760" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF781F" stop-opacity="0.08"/>
      <stop offset="16%" stop-color="#FF9738" stop-opacity="0.9"/>
      <stop offset="72%" stop-color="#FFB963" stop-opacity="0.95"/>
      <stop offset="100%" stop-color="#FFF0D0" stop-opacity="1"/>
    </linearGradient>
  </defs>

  <!-- Soft outer orange energy aura -->
  <g filter="url(#mobile-strand-aura)" stroke="#FF6B14" stroke-width="6" stroke-opacity="0.34" stroke-linecap="round">
    <path d="M 115 110 C 115 265, 186 385, 198 515 C 204 605, 199 685, 200 765"/>
    <path d="M 285 210 C 285 335, 214 415, 202 520 C 196 608, 201 688, 200 765"/>
    <path d="M 130 325 C 145 415, 190 465, 199 545 C 203 622, 199 695, 200 765"/>
  </g>

  <!-- Primary thin luminous amber filaments -->
  <g filter="url(#mobile-strand-glow)" stroke-linecap="round">
    <path d="M 115 110 C 115 265, 186 385, 198 515 C 204 605, 199 685, 200 765" stroke="url(#mobile-strand-grad-1)" stroke-width="1.8"/>
    <path d="M 285 210 C 285 335, 214 415, 202 520 C 196 608, 201 688, 200 765" stroke="url(#mobile-strand-grad-2)" stroke-width="1.8"/>
    <path d="M 130 325 C 145 415, 190 465, 199 545 C 203 622, 199 695, 200 765" stroke="url(#mobile-strand-grad-3)" stroke-width="1.8"/>
  </g>

  <!-- Companion micro-filaments -->
  <g stroke="#FFB35C" stroke-width="0.75" stroke-opacity="0.46" stroke-linecap="round">
    <path d="M 122 135 C 126 278, 192 396, 201 522 C 206 608, 197 686, 199 765"/>
    <path d="M 278 232 C 272 346, 208 424, 199 528 C 194 612, 203 688, 201 765"/>
    <path d="M 138 345 C 154 426, 194 474, 202 552 C 205 626, 198 696, 200 765"/>
  </g>

  <!-- Hot incandescent white-gold core threads -->
  <g stroke="#FFF4DF" stroke-width="0.8" stroke-opacity="0.84" stroke-linecap="round">
    <path d="M 126 150 C 128 282, 188 392, 198 518 C 204 605, 199 685, 200 765"/>
    <path d="M 274 240 C 272 350, 212 422, 202 522 C 196 608, 201 688, 200 765"/>
    <path d="M 142 352 C 156 430, 191 472, 199 546 C 203 622, 199 695, 200 765"/>
  </g>
</svg>
''');
  }
}
