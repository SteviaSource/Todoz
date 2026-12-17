import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'stv.dart';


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
/// Link card (design frame 08): raised row, favicon in a selected-grey
/// cell, domain in Fira, the URL in Hack, the open glyph on the right.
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
    final domain = domainFromUrl(url);
    final favicon = faviconUrl(url);
    const globe = StvIcon(StvGlyph.globe, size: 18, color: Stv.grey300);
    final shortUrl = url.replaceFirst(RegExp(r'^https?://(www\.)?'), '');

    return Tap(
      onTap: _open,
      semanticLabel: 'Open $domain',
      child: Container(
        height: 56,
        color: Stv.raised,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              color: Stv.selected,
              alignment: Alignment.center,
              child: favicon.isNotEmpty
                  ? Image.network(favicon, width: 18, height: 18, errorBuilder: (_, _, _) => globe)
                  : globe,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(domain, maxLines: 1, overflow: TextOverflow.ellipsis, style: Stv.sansStyle(15)),
                  const SizedBox(height: 3),
                  Text(shortUrl, maxLines: 1, overflow: TextOverflow.ellipsis, style: Stv.monoStyle(11, color: Stv.grey500)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const StvIcon(StvGlyph.open, size: 16, color: Stv.grey300),
          ],
        ),
      ),
    );
  }
}

/// "LINKS" label + one card per URL found in the notes.
class LinkPreviews extends StatelessWidget {
  const LinkPreviews({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final urls = extractUrls(text);
    if (urls.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Links'),
        const SizedBox(height: 2),
        for (final url in urls)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: LinkPreviewCard(url: url)),
      ],
    );
  }
}
