import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/attachment_upload_helper.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../services/offline/attachment_opener/attachment_opener_platform.dart';
import '../../state/guided_tour_providers.dart';
import '../ui/ui.dart';

/// A document with what is useful while looking at it
class ViewedDocument {
  final String attachment;
  final String? title;

  /// What it belongs to, such as the name of a stay
  final String? source;
  final String? code;

  /// Where to go with it
  final String? address;

  const ViewedDocument(this.attachment,
      {this.title, this.source, this.code, this.address});

  String get name =>
      title ?? AttachmentUploadHelper.formatAttachmentLabel(attachment);
}

/// Documents on the full screen. Swiping goes to the next one. Looking at one
/// also saves it on the device.
class DocumentViewerScreen extends StatefulWidget {
  final List<ViewedDocument> documents;
  final int initialIndex;

  const DocumentViewerScreen(
      {super.key, required this.documents, this.initialIndex = 0});

  static Future<void> open(BuildContext context, List<ViewedDocument> documents,
          {int initialIndex = 0}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DocumentViewerScreen(
            documents: documents, initialIndex: initialIndex),
      ));

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  late int _index = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    final document = widget.documents[_index];
    return PageFrame(
      key: const ValueKey('document_viewer'),
      title: document.name,
      subtitle: document.source,
      body: DocumentViewer(
        documents: widget.documents,
        index: _index,
        onChanged: (index) => setState(() => _index = index),
      ),
    );
  }
}

/// The documents with dots and actions below them, on a screen of its own or
/// beside the list of the wallet
class DocumentViewer extends ConsumerStatefulWidget {
  final List<ViewedDocument> documents;
  final int index;
  final ValueChanged<int> onChanged;

  const DocumentViewer(
      {super.key,
      required this.documents,
      required this.index,
      required this.onChanged});

  @override
  ConsumerState<DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends ConsumerState<DocumentViewer> {
  @override
  void initState() {
    super.initState();
    reachedInTour(ref, TourPlace.document);
  }

  late final _pages = PageController(initialPage: widget.index);
  bool _isZoomed = false;

  @override
  void didUpdateWidget(DocumentViewer old) {
    super.didUpdateWidget(old);
    // Something else was picked in the list
    if (widget.index != old.index &&
        _pages.hasClients &&
        _pages.page?.round() != widget.index) {
      _pages.jumpToPage(widget.index);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    final duration = calmMotion(context);
    if (duration == Duration.zero) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index, duration: duration, curve: TideMotion.ease);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final count = widget.documents.length;
    final document = widget.documents[widget.index];
    final (code, address) = (document.code, document.address);
    return Column(children: [
      Expanded(
        child: PageView.builder(
          key: const ValueKey('attachment_carousel'),
          controller: _pages,
          // While zoomed in, dragging moves the picture instead.
          physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
          itemCount: count,
          onPageChanged: (index) {
            setState(() => _isZoomed = false);
            widget.onChanged(index);
          },
          itemBuilder: (_, index) => _DocumentPage(
            key: ValueKey('attachment_page_${widget.documents[index].attachment}'),
            document: widget.documents[index],
            onZoomChanged: (zoomed) {
              if (zoomed != _isZoomed) setState(() => _isZoomed = zoomed);
            },
          ),
        ),
      ),
      SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (count > 1)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                  tooltip: 'Previous document',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed:
                      widget.index > 0 ? () => _goTo(widget.index - 1) : null,
                ),
                Semantics(
                  label: '${widget.index + 1} of $count',
                  excludeSemantics: true,
                  child: count > 9
                      ? Text('${widget.index + 1} of $count',
                          style:
                              TideText.label.copyWith(color: c.inkMuted))
                      : Row(children: [
                          for (var i = 0; i < count; i++)
                            Container(
                              width: 8,
                              height: 8,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 3.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == widget.index
                                    ? c.primary
                                    : c.lineStrong.withValues(alpha: .4),
                              ),
                            ),
                        ]),
                ),
                IconButton(
                  tooltip: 'Next document',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: widget.index < count - 1
                      ? () => _goTo(widget.index + 1)
                      : null,
                ),
              ]),
            if (code != null || address != null)
              ButtonRow(children: [
                if (code != null)
                  OutlinedButton.icon(
                    onPressed: () => copyText(context, code),
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    label: const Text('Copy code'),
                  ),
                if (address != null)
                  OutlinedButton.icon(
                    onPressed: () => MapLauncherHelper.openAddress(address),
                    icon: const Icon(Icons.map_outlined, size: 20),
                    label: const Text('Directions'),
                  ),
              ]),
          ]),
        ),
      ),
    ]);
  }
}

class _DocumentPage extends StatefulWidget {
  final ViewedDocument document;
  final ValueChanged<bool> onZoomChanged;

  const _DocumentPage(
      {super.key, required this.document, required this.onZoomChanged});

  @override
  State<_DocumentPage> createState() => _DocumentPageState();
}

class _DocumentPageState extends State<_DocumentPage> {
  final _zoom = TransformationController();
  final _cache = AttachmentCacheService();
  bool _loading = true;
  Uint8List? _bytes;
  String? _path;

  String get _url =>
      AttachmentUploadHelper.extractUrlOrPath(widget.document.attachment);
  bool get _isImage => AttachmentCacheService.isImage(_url);
  bool get _isPdf => AttachmentCacheService.isPdf(_url);
  bool get _isSaved => _bytes != null;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(
        () => widget.onZoomChanged(_zoom.value.getMaxScaleOnAxis() > 1.01));
    _load();
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    Uint8List? bytes;
    String? path;
    try {
      bytes = await _cache.isCached(_url)
          ? await _cache.getCachedBytes(_url)
          : _url.startsWith('http')
              ? await _cache.downloadAndCache(_url)
              : null;
      if (bytes != null) path = await _cache.getCachedFilePath(_url);
    } catch (e) {
      debugPrint('Could not load a document: $e');
    }
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _path = path;
      _loading = false;
    });
  }

  Future<void> _openElsewhere() async {
    if (_bytes != null || (_path != null && !kIsWeb)) {
      final opened = await AttachmentOpener.openAttachment(
        localFilePath: _path,
        fileBytes: _bytes,
        fileName: widget.document.name,
        mimeType: AttachmentCacheService.resolveMimeType(_url),
      );
      if (opened) return;
    }
    if (AttachmentUploadHelper.isUrl(_url)) {
      try {
        final uri = Uri.parse(_url);
        if (await canLaunchUrl(uri) &&
            await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    showMessage(
        context,
        _isSaved
            ? 'No app on this device can open this document'
            : 'This document isn\'t saved here. Connect to the internet to '
                'open it.');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Center(
          child: Semantics(
              label: 'Loading', child: const CircularProgressIndicator()));
    }
    final bytes = _bytes;
    if (_isImage && (bytes != null || AttachmentUploadHelper.isUrl(_url))) {
      Widget failed(BuildContext _, Object _, StackTrace? _) => _card();
      return InteractiveViewer(
        transformationController: _zoom,
        minScale: 1,
        maxScale: 5,
        child: Padding(
          padding: const EdgeInsets.all(TideSpace.s3),
          child: Center(
            child: Semantics(
              image: true,
              label: widget.document.name,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(TideRadius.small),
                child: bytes != null
                    ? Image.memory(bytes,
                        fit: BoxFit.contain, errorBuilder: failed)
                    : Image.network(_url,
                        fit: BoxFit.contain, errorBuilder: failed),
              ),
            ),
          ),
        ),
      );
    }
    return _card();
  }

  Widget _card() {
    final c = context.tide;
    final online = AttachmentUploadHelper.isUrl(_url);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(TideSpace.s4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SurfaceBlock(
            padding: const EdgeInsets.all(TideSpace.s6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(
                  _isPdf
                      ? Icons.picture_as_pdf_rounded
                      : Icons.insert_drive_file_rounded,
                  size: 48,
                  color: c.primary),
              const SizedBox(height: TideSpace.s3),
              Text(widget.document.name,
                  textAlign: TextAlign.center, style: TideText.heading),
              const SizedBox(height: TideSpace.s2),
              if (_isSaved)
                const StatusBadge('Saved on this device',
                    icon: Icons.check_rounded, tone: BadgeTone.ok)
              else
                Text(
                  online
                      ? 'It isn\'t saved on this device yet. Check your '
                          'connection and try again.'
                      : 'Only the name was saved, so there is nothing to open.',
                  textAlign: TextAlign.center,
                  style: TideText.body.copyWith(color: c.inkMuted),
                ),
              if (_isSaved || online) ...[
                const SizedBox(height: TideSpace.s4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openElsewhere,
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                    label: const Text('Open document'),
                  ),
                ),
              ],
              if (!_isSaved && online) ...[
                const SizedBox(height: TideSpace.s1),
                TextButton(
                    onPressed: _load, child: const Text('Try again')),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
