import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_router/jaspr_router.dart';

import 'components/footer.dart';
import 'components/header.dart';
import 'pages/docs.dart';
import 'pages/get_started.dart';
import 'pages/home.dart';

class App extends StatelessComponent {
  const App({super.key});

  @override
  Component build(BuildContext context) {
    return div(classes: 'site-shell', [
      const Header(),
      Router(
        routes: [
          Route(
            path: '/',
            title: 'OpenGolden — An open standard for golden test screenshots',
            builder: (context, state) => const Home(),
          ),
          Route(
            path: '/get-started',
            title: 'Get Started — OpenGolden',
            builder: (context, state) => const GetStartedPage(),
          ),
          Route(
            path: '/docs',
            title: 'Docs — OpenGolden',
            builder: (context, state) => const DocsPage(),
          ),
        ],
      ),
      const Footer(),
    ]);
  }
}
