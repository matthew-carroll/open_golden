# OpenGolden Website

Static site for [opengolden.org](https://opengolden.org), built with [Jaspr](https://jaspr.site/).

## Prerequisites

- Dart SDK (`>=3.8.0`)
- Jaspr CLI (`dart pub global activate jaspr_cli 0.24.0-beta.3`)

## Development

```bash
dart pub get
jaspr serve
```

## Build

```bash
jaspr build --sitemap-domain opengolden.org
```

The static output is written to `build/jaspr/`.

