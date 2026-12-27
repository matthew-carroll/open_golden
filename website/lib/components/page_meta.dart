import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

const String _siteOrigin = 'https://opengolden.org';
const String _siteName = 'OpenGolden';

class PageMeta extends StatelessComponent {
  const PageMeta({
    required this.path,
    required this.title,
    required this.description,
    required this.imagePath,
    required this.imageAlt,
    super.key,
  });

  final String path;
  final String title;
  final String description;
  final String imagePath;
  final String imageAlt;

  @override
  Component build(BuildContext context) {
    final canonicalUrl = '$_siteOrigin$path';
    final imageUrl = '$_siteOrigin$imagePath';

    return Document.head(
      title: title,
      meta: {
        'description': description,
        'twitter:card': 'summary_large_image',
        'twitter:url': canonicalUrl,
        'twitter:title': title,
        'twitter:description': description,
        'twitter:image': imageUrl,
        'twitter:image:alt': imageAlt,
      },
      children: [
        link(rel: 'canonical', href: canonicalUrl),
        meta(attributes: {'property': 'og:type', 'content': 'website'}),
        meta(attributes: {'property': 'og:site_name', 'content': _siteName}),
        meta(attributes: {'property': 'og:locale', 'content': 'en_US'}),
        meta(attributes: {'property': 'og:url', 'content': canonicalUrl}),
        meta(attributes: {'property': 'og:title', 'content': title}),
        meta(attributes: {'property': 'og:description', 'content': description}),
        meta(attributes: {'property': 'og:image', 'content': imageUrl}),
        meta(attributes: {'property': 'og:image:secure_url', 'content': imageUrl}),
        meta(attributes: {'property': 'og:image:type', 'content': 'image/jpeg'}),
        meta(attributes: {'property': 'og:image:width', 'content': '1200'}),
        meta(attributes: {'property': 'og:image:height', 'content': '630'}),
        meta(attributes: {'property': 'og:image:alt', 'content': imageAlt}),
      ],
    );
  }
}
