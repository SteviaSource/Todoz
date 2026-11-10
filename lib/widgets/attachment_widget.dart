import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/vault_backend.dart';
import '../services/vault_repository.dart';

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
  /// Called after the attachment is deleted, so the parent can refresh its list.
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
          if (isPreviewableImage(widget.fileName)) {
            _imageBytes = Uint8List.fromList(bytes);
          }
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  /// Opens the file in the system's default app.
  Future<void> _openInApp() async {
    try {
      await widget.backend.openAttachment(widget.todoId, widget.fileName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  /// Tapping the card: show inline preview for images, open in app for others.
  void _onTap() {
    if (isPreviewableImage(widget.fileName) && _imageBytes != null) {
      _showImagePreview();
    } else {
      _openInApp();
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete attachment'),
        content: Text('Delete "${widget.fileName}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.backend.deleteAttachment(widget.todoId, widget.fileName);
      if (mounted) {
        widget.onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Deleted "${widget.fileName}"'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not delete file: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _showImagePreview() {
    if (_imageBytes == null) return;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (ctx) => _ImagePreviewWrapper(
        child: _ImagePreviewDialog(
          imageBytes: _imageBytes!,
          fileName: widget.fileName,
          backend: widget.backend,
          todoId: widget.todoId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Show image preview card for images
    if (isPreviewableImage(widget.fileName)) {
      return _buildImageCard(scheme);
    }
    // Show icon card for other files
    return _buildIconCard(scheme);
  }

  Widget _buildImageCard(ColorScheme scheme) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                    child: _loading
                        ? Container(
                            height: 150,
                            color: scheme.surface,
                            child: const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                          )
                        : _imageBytes != null
                            ? Image.memory(
                                _imageBytes!,
                                height: 150,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => _buildImagePlaceholder(),
                              )
                            : _buildImagePlaceholder(),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.open_in_new, size: 18, color: Colors.white),
                            tooltip: 'Open in app',
                            onPressed: _openInApp,
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.white),
                            tooltip: 'Delete',
                            onPressed: _delete,
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.fileName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _loading ? '' : formatFileSize(_fileSize),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePlaceholder() {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = fileIconForName(widget.fileName);
    return Container(
      height: 150,
      color: scheme.surface,
      child: Center(
        child: Icon(icon, size: 48, color: color.withValues(alpha: 0.4)),
      ),
    );
  }

  Widget _buildIconCard(ColorScheme scheme) {
    final (icon, color) = fileIconForName(widget.fileName);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.fileName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _loading ? 'Loading...' : formatFileSize(_fileSize),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.open_in_new, size: 18),
                tooltip: 'Open in app',
                onPressed: _openInApp,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
                color: scheme.secondary,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 18),
                tooltip: 'Delete',
                onPressed: _delete,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
                color: Colors.redAccent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounds the top corners and adds swipe-down-to-close.
class _ImagePreviewWrapper extends StatefulWidget {
  const _ImagePreviewWrapper({required this.child});
  final Widget child;

  @override
  State<_ImagePreviewWrapper> createState() => _ImagePreviewWrapperState();
}

class _ImagePreviewWrapperState extends State<_ImagePreviewWrapper> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: true,
        child: GestureDetector(
          onVerticalDragEnd: (details) {
            if (details.primaryVelocity != null && details.primaryVelocity! > 300) {
              Navigator.of(context).pop();
            }
          },
          child: Container(
            alignment: Alignment.bottomCenter,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fullscreen image preview dialog.
class _ImagePreviewDialog extends StatelessWidget {
  const _ImagePreviewDialog({
    required this.imageBytes,
    required this.fileName,
    required this.backend,
    required this.todoId,
  });

  final Uint8List imageBytes;
  final String fileName;
  final VaultBackend backend;
  final String todoId;

  Future<void> _openInApp(BuildContext context) async {
    Navigator.of(context).pop();
    try {
      await backend.openAttachment(todoId, fileName);
    } catch (e) {
      // Silently ignore — no app found
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          // Drag handle
          Align(
            alignment: Alignment.center,
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Header bar
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Text(
                  fileName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.open_in_new, size: 22),
                  tooltip: 'Open in app',
                  onPressed: () => _openInApp(context),
                  color: scheme.secondary,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          // Image content
          Expanded(
            child: Center(
              child: InteractiveViewer(
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fetches and displays the attachments for a given todo.
class AttachmentsList extends StatefulWidget {
  const AttachmentsList({
    super.key,
    required this.todoId,
    required this.backend,
    this.repo,
  });

  final String todoId;
  final VaultBackend backend;
  /// Optional repository reference to listen for reload events.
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
    // Listen for repo changes and refresh the attachment list
    if (widget.repo != null) {
      widget.repo!.addListener(_onRepoChanged);
    }
  }

  @override
  void didUpdateWidget(AttachmentsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Handle repo change
    if (oldWidget.repo != widget.repo) {
      oldWidget.repo?.removeListener(_onRepoChanged);
      widget.repo?.addListener(_onRepoChanged);
    }
    // Handle todoId change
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
    if (mounted) {
      setState(() {
        _attachmentsFuture = widget.backend.listAttachments(widget.todoId);
      });
    }
  }

  void _refresh() {
    setState(() {
      _attachmentsFuture = widget.backend.listAttachments(widget.todoId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<List<String>>(
      future: _attachmentsFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData || (snapshot.data?.isEmpty ?? true)) {
          return const SizedBox.shrink();
        }

        final files = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              'Attachments',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            ...files.map((fileName) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: AttachmentCard(
                    fileName: fileName,
                    todoId: widget.todoId,
                    backend: widget.backend,
                    onDeleted: _refresh,
                  ),
                )),
          ],
        );
      },
    );
  }
}
