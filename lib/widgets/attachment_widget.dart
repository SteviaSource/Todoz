import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/vault_backend.dart';
import '../services/vault_repository.dart';
import 'stv.dart';

/// Returns true if the file is a previewable image type.
bool isPreviewableImage(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  return ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext);
}

/// Returns a file icon and color based on the file extension.
(IconData, Color) fileIconForName(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  switch (ext) {
    case 'jpg':
    case 'jpeg':
    case 'png':
    case 'gif':
    case 'webp':
    case 'svg':
    case 'bmp':
      return (Icons.image, Colors.tealAccent);
    case 'pdf':
      return (Icons.picture_as_pdf, Colors.redAccent);
    case 'mp3':
    case 'wav':
    case 'ogg':
    case 'm4a':
      return (Icons.audiotrack, Colors.deepPurpleAccent);
    case 'mp4':
    case 'mov':
    case 'avi':
    case 'mkv':
      return (Icons.videocam, Colors.orangeAccent);
    case 'zip':
    case 'rar':
    case '7z':
    case 'tar':
    case 'gz':
      return (Icons.folder_zip, Colors.amber);
    case 'doc':
    case 'docx':
      return (Icons.description, Colors.blue);
    case 'xls':
    case 'xlsx':
      return (Icons.table_chart, Colors.green);
    case 'ppt':
    case 'pptx':
      return (Icons.slideshow, Colors.deepOrange);
    case 'txt':
    case 'md':
    case 'csv':
      return (Icons.article, Colors.lightBlue);
    default:
      return (Icons.attach_file, Colors.grey);
  }
}

/// Formats a file size in human-readable form.
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

/// A clickable card that displays an attached file with preview support.
/// Design glyph + tint for a file: PDFs get the signal red doc, images the
/// image glyph, everything else a grey doc.
(StvGlyph, Color) fileGlyphForName(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  if (ext == 'pdf') return (StvGlyph.doc, Stv.signal);
  if (isPreviewableImage(fileName) || ext == 'svg') return (StvGlyph.image, Stv.grey300);
  return (StvGlyph.doc, Stv.grey300);
}

/// One attachment: images as a 104 dp square thumbnail (tap = preview,
/// long-press = delete), other files as an outlined card with name, type
/// and size, open and delete buttons.
class AttachmentCard extends StatefulWidget {
  const AttachmentCard({
    super.key,
    required this.fileName,
    required this.todoId,
    required this.backend,
    this.onDeleted,
  });

  final String fileName;
  final String todoId;
  final VaultBackend backend;
  final VoidCallback? onDeleted;

  @override
  State<AttachmentCard> createState() => _AttachmentCardState();
}

class _AttachmentCardState extends State<AttachmentCard> {
  int _fileSize = 0;
  Uint8List? _imageBytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFile();
  }

  Future<void> _loadFile() async {
    try {
      final bytes = await widget.backend.readAttachment(widget.todoId, widget.fileName);
      if (mounted) {
        setState(() {
          _fileSize = bytes.length;
          if (isPreviewableImage(widget.fileName)) _imageBytes = Uint8List.fromList(bytes);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openInApp() async {
    try {
      await widget.backend.openAttachment(widget.todoId, widget.fileName);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Could not open file: $e'));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete attachment?',
      body: '“${widget.fileName}” will be removed from your vault.',
    );
    if (!ok) return;
    try {
      await widget.backend.deleteAttachment(widget.todoId, widget.fileName);
      if (mounted) {
        widget.onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Deleted “${widget.fileName}”'));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Could not delete file: $e'));
    }
  }

  void _showImagePreview() {
    if (_imageBytes == null) {
      _openInApp();
      return;
    }
    showStvSheet<void>(
      context,
      fullHeight: true,
      builder: (ctx) => StvSheetFrame(
        title: widget.fileName,
        expand: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StvIconButton(StvGlyph.open, tooltip: 'Open in app', size: 18, color: Stv.grey300, onPressed: () {
              Navigator.pop(ctx);
              _openInApp();
            }),
            StvIconButton(StvGlyph.trash, tooltip: 'Delete', size: 18, color: Stv.signal, onPressed: () {
              Navigator.pop(ctx);
              _delete();
            }),
          ],
        ),
        child: InteractiveViewer(child: Center(child: Image.memory(_imageBytes!, fit: BoxFit.contain))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isPreviewableImage(widget.fileName)) return _thumbnail();
    return _fileCard();
  }

  Widget _thumbnail() {
    return Semantics(
      button: true,
      label: 'Image ${widget.fileName}',
      child: GestureDetector(
        onTap: _showImagePreview,
        onLongPress: _delete,
        child: Container(
          width: 104,
          height: 104,
          color: Stv.selected,
          child: _loading
              ? const SizedBox.shrink()
              : _imageBytes != null
                  ? Image.memory(_imageBytes!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _placeholder())
                  : _placeholder(),
        ),
      ),
    );
  }

  Widget _placeholder() =>
      const Center(child: StvIcon(StvGlyph.image, size: 28, color: Stv.grey500));

  Widget _fileCard() {
    final (glyph, tint) = fileGlyphForName(widget.fileName);
    final ext = widget.fileName.contains('.') ? widget.fileName.split('.').last.toUpperCase() : 'FILE';
    return Tap(
      onTap: _openInApp,
      semanticLabel: 'Open ${widget.fileName}',
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(border: Border.all(color: Stv.line, width: Stv.outline)),
        child: Row(
          children: [
            StvIcon(glyph, size: 18, color: tint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Stv.sansStyle(15)),
                  const SizedBox(height: 2),
                  Text(
                    _loading ? '$ext · …' : '$ext · ${formatFileSize(_fileSize).toUpperCase()}',
                    style: Stv.monoStyle(11, color: Stv.grey500),
                  ),
                ],
              ),
            ),
            StvIconButton(StvGlyph.trash, tooltip: 'Delete', size: 16, color: Stv.grey500, box: 44, onPressed: _delete),
          ],
        ),
      ),
    );
  }
}

/// "ATTACHMENTS · n" and the attachments of a task, refreshed whenever the
/// repository changes.
class AttachmentsList extends StatefulWidget {
  const AttachmentsList({super.key, required this.todoId, required this.backend, this.repo});

  final String todoId;
  final VaultBackend backend;
  final VaultRepository? repo;

  @override
  State<AttachmentsList> createState() => _AttachmentsListState();
}

class _AttachmentsListState extends State<AttachmentsList> {
  late Future<List<String>> _attachmentsFuture;

  @override
  void initState() {
    super.initState();
    _attachmentsFuture = widget.backend.listAttachments(widget.todoId);
    widget.repo?.addListener(_onRepoChanged);
  }

  @override
  void didUpdateWidget(AttachmentsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo) {
      oldWidget.repo?.removeListener(_onRepoChanged);
      widget.repo?.addListener(_onRepoChanged);
    }
    if (oldWidget.todoId != widget.todoId) {
      _attachmentsFuture = widget.backend.listAttachments(widget.todoId);
    }
  }

  @override
  void dispose() {
    widget.repo?.removeListener(_onRepoChanged);
    super.dispose();
  }

  void _onRepoChanged() {
    if (mounted) setState(() => _attachmentsFuture = widget.backend.listAttachments(widget.todoId));
  }

  void _refresh() => _onRepoChanged();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _attachmentsFuture,
      builder: (context, snapshot) {
        final files = snapshot.data ?? const <String>[];
        if (files.isEmpty) return const SizedBox.shrink();
        final images = files.where(isPreviewableImage).toList();
        final others = files.where((f) => !isPreviewableImage(f)).toList();
        Widget card(String f) => AttachmentCard(
              key: ValueKey('att-$f'),
              fileName: f,
              todoId: widget.todoId,
              backend: widget.backend,
              onDeleted: _refresh,
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 22),
            FieldLabel('Attachments · ${files.length}'),
            const SizedBox(height: 2),
            LayoutBuilder(builder: (context, c) {
              // One image + files: the files sit next to the thumbnail (frame 08).
              final beside = images.length == 1 && others.isNotEmpty;
              final fileWidth = beside ? c.maxWidth - 116 : c.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final f in images) card(f),
                  if (beside)
                    SizedBox(
                      width: fileWidth,
                      child: Column(
                        children: [
                          for (final f in others)
                            Padding(padding: const EdgeInsets.only(bottom: 8), child: card(f)),
                        ],
                      ),
                    )
                  else
                    for (final f in others) SizedBox(width: fileWidth, child: card(f)),
                ],
              );
            }),
          ],
        );
      },
    );
  }
}
