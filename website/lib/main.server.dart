/// The entrypoint for the **server** environment.
library;

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import 'app.dart';
import 'main.server.options.dart';

void main() {
  Jaspr.initializeApp(
    options: defaultServerOptions,
  );

  runApp(
    Document(
      title: 'OpenGolden — An open standard for golden test screenshots',
      lang: 'en',
      meta: {
        'description': 'Multi-image scenes, renderer data, and custom bounds—embedded inside standard PNGs.',
        'theme-color': '#08090C',
      },
      head: [
        link(rel: 'preconnect', href: 'https://fonts.googleapis.com'),
        link(
          rel: 'preconnect',
          href: 'https://fonts.gstatic.com',
          attributes: {'crossorigin': ''},
        ),
        link(
          rel: 'stylesheet',
          href: 'https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500&display=swap',
        ),
        link(rel: 'icon', href: '/favicon.ico', attributes: {'sizes': 'any'}),
        link(rel: 'icon', type: 'image/svg+xml', href: '/images/opengolden-logo.svg'),
        link(rel: 'stylesheet', href: '/styles.css'),
      ],
      body: const App(),
    ),
  );
}
