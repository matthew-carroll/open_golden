import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/get_started_interactive.dart';
import '../components/page_meta.dart';

class GetStartedPage extends StatelessComponent {
  const GetStartedPage({super.key});

  @override
  Component build(BuildContext context) {
    return Component.fragment([
      const PageMeta(
        path: '/get-started',
        title: 'Get Started — OpenGolden',
        description: 'Install the official OpenGolden SDK for Dart, Swift, Kotlin, TypeScript, Python, Rust, or .NET and start reading and writing multi-image golden PNGs.',
        imagePath: '/images/og/get-started.jpg',
        imageAlt:
            'Get Started with OpenGolden — Official SDKs for Dart, Swift, Kotlin, TypeScript, Python, Rust, and .NET.',
      ),
      main_(classes: 'get-started-main', [
        section(classes: 'get-started-hero', [
          h1(classes: 'get-started-title', [.text('Get Started')]),
          p(classes: 'get-started-subtitle', [
            .text(
              'Choose your platform to install the official package and start reading and writing multi-image golden scenes.',
            ),
          ]),
        ]),

        section(classes: 'get-started-content', [
          const GetStartedInteractive(),
        ]),
      ]),
    ]);
  }
}
