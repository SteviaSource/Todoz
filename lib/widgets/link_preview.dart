import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';


/// Extracts HTTP/HTTPS URLs from markdown text.
///
/// Returns up to [maxLinks] unique URLs found in the text.
List<String> extractUrls(String text, {int maxLinks = 10}) {
  final urls = <String>{};
  final regex = RegExp(
    r"https?://[A-Za-z0-9._~:/?#\[\@!$&'()*+,;=%-]+",
  );
  for (final match in regex.allMatches(text)) {
    if (urls.length >= maxLinks) break;
    String url = match.group(0)!;
    // Remove trailing punctuation that is likely not part of the URL
    while (url.endsWith('.') || url.endsWith(',') || url.endsWith(')' ) || url.endsWith(';') || url.endsWith(':')) {
      url = url.substring(0, url.length - 1);
    }
    urls.add(url);
  }
  return urls.toList();
}

/// Returns the domain name from a URL for display.
String domainFromUrl(String url) {
  try {
    return Uri.parse(url).host;
  } catch (_) {
    return url;
  }
}

/// Returns the favicon URL for a given URL.
String faviconUrl(String url) {
  try {
    final uri = Uri.parse(url);
    return 'https://www.google.com/s2/favicons?domain=${uri.host}&sz=32';
  } catch (_) {
    return '';
  }
}

/// A clickable link preview card showing the site's favicon and domain.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.url});

  final String url;

  Future<void> _open() async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final domain = domainFromUrl(url);
    final favicon = faviconUrl(url);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _open,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              // Favicon
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: favicon.isNotEmpty
                    ? Image.network(
                        favicon,
                        width: 20,
                        height: 20,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.language,
                          size: 14,
                          color: scheme.outline,
                        ),
                      )
                    : Icon(
                        Icons.language,
                        size: 14,
                        color: scheme.outline,
                      ),
              ),
              const SizedBox(width: 10),
              // Domain and URL
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      domain,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      url,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.outline,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.open_in_new,
                size: 16,
                color: scheme.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders a list of link preview cards extracted from the given text.
class LinkPreviews extends StatelessWidget {
  const LinkPreviews({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urls = extractUrls(text);
    if (urls.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Links',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        ...urls.map((url) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: LinkPreviewCard(url: url),
            )),
      ],
    );
  }
}
