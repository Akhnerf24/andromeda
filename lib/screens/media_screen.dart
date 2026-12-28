import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/master_data.dart';
import '../models/media_video.dart';
import '../services/local_media_repository.dart';
import '../utils/formatters.dart';
import '../widgets/video_player_dialog.dart';

class MediaScreen extends StatefulWidget {
  const MediaScreen({
    super.key,
    this.repository,
    this.onLockApp,
  });

  final MediaRepository? repository;
  final VoidCallback? onLockApp;

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  late final MediaRepository _repository;
  final _searchController = TextEditingController();

  List<MediaVideo> _videos = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalMediaRepository();
    _loadVideos();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadVideos() async {
    setState(() => _isLoading = true);
    final items = await _repository.fetchVideos();
    if (!mounted) return;
    setState(() {
      _videos = items;
      _isLoading = false;
    });
  }

  List<MediaVideo> get _filteredVideos {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _videos;
    return _videos.where((v) {
      final hay = [
        v.title,
        v.description ?? '',
        v.fileName,
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  int get _totalBytes =>
      _videos.fold<int>(0, (sum, video) => sum + video.fileSizeBytes);

  Future<void> _openUploadDialog() async {
    final result = await showDialog<_UploadVideoResult>(
      context: context,
      builder: (_) => const _UploadVideoDialog(),
    );
    if (result == null) return;

    setState(() => _isSaving = true);
    try {
      final saved = await _repository.saveVideo(
        title: result.title,
        description: result.description,
        sourceFileName: result.fileName,
        sourcePath: result.sourcePath,
        bytes: result.bytes,
      );
      if (!mounted) return;
      setState(() {
        _videos = [saved, ..._videos];
        _isSaving = false;
      });
      _showSnackBar(
        'Video "${saved.title}" tersimpan permanen di perangkat lokal.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menyimpan video: $error', isError: true);
    }
  }

  Future<void> _confirmDelete(MediaVideo video) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Video Lokal?'),
        content: Text(
          'Video "${video.title}" (${video.formattedSize}) akan dihapus dari penyimpanan lokal perangkat ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _repository.deleteVideo(video);
      if (!mounted) return;
      setState(() {
        _videos = _videos.where((v) => v.id != video.id).toList();
        _isSaving = false;
      });
      _showSnackBar('Video "${video.title}" dihapus dari perangkat.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menghapus video: $error', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFC62828) : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredVideos;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E242B),
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Media Video',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              '${BrandInfo.brandName} • ${BrandInfo.distributorName} • Tersimpan Lokal',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (widget.onLockApp != null)
            IconButton(
              tooltip: 'Kunci Aplikasi',
              onPressed: widget.onLockApp,
              icon: const Icon(Icons.lock_outline_rounded),
            ),
          IconButton(
            tooltip: 'Muat Ulang Daftar Video',
            onPressed: _isSaving ? null : _loadVideos,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isSaving) const LinearProgressIndicator(minHeight: 3),
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _InfoPill(
                      icon: Icons.video_library_rounded,
                      label: '${_videos.length} Video',
                      color: const Color(0xFF1E3A5F),
                    ),
                    _InfoPill(
                      icon: Icons.storage_rounded,
                      label: formatFileSize(_totalBytes),
                      color: const Color(0xFF2E7D32),
                    ),
                    const _InfoPill(
                      icon: Icons.offline_pin_rounded,
                      label: 'Putar Offline • Tanpa Download Ulang',
                      color: Color(0xFF00695C),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (kIsWeb) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFCC80)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: Color(0xFFEF6C00),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Penyimpanan file video lokal permanen bekerja penuh di aplikasi Android/iOS/Desktop.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Cari judul video, keterangan, atau nama file...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF3F4F6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? _buildEmptyState()
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 760;
                          if (isWide) {
                            return GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 380,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 1.5,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) =>
                                  _buildVideoCard(filtered[index]),
                            );
                          }
                          return ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildVideoCard(filtered[index]),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSaving ? null : _openUploadDialog,
        backgroundColor: const Color(0xFF1E3A5F),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.video_call_rounded),
        label: const Text('Upload Video'),
      ),
    );
  }

  Widget _buildVideoCard(MediaVideo video) {
    return Card(
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: InkWell(
        onTap: () => showLocalVideoPlayerDialog(context, video: video),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 120,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1E242B), Color(0xFF1E3A5F)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.play_circle_filled_rounded,
                    color: Colors.white,
                    size: 52,
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E7D32).withOpacity(0.92),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.offline_pin_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Lokal',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        video.formattedSize,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          video.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111827),
                          ),
                        ),
                        if (video.description != null &&
                            video.description!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            video.description!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          '${video.formattedDate} • ${video.fileName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus Video',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isSaving ? null : () => _confirmDelete(video),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: Color(0xFFC62828),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_outlined,
              size: 56,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isEmpty
                  ? 'Belum ada video di menu Media'
                  : 'Video tidak ditemukan',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _searchQuery.isEmpty
                  ? 'Upload video edukasi/produk di sini. Video otomatis tersimpan lokal di perangkat sehingga dapat diputar ulang tanpa download berulang.'
                  : 'Coba ubah kata kunci pencarian.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
            if (_searchQuery.isEmpty) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A5F),
                ),
                onPressed: _openUploadDialog,
                icon: const Icon(Icons.video_call_rounded),
                label: const Text('Upload Video Pertama'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadVideoResult {
  const _UploadVideoResult({
    required this.title,
    this.description,
    required this.fileName,
    this.sourcePath,
    this.bytes,
  });

  final String title;
  final String? description;
  final String fileName;
  final String? sourcePath;
  final Uint8List? bytes;
}

class _UploadVideoDialog extends StatefulWidget {
  const _UploadVideoDialog();

  @override
  State<_UploadVideoDialog> createState() => _UploadVideoDialogState();
}

class _UploadVideoDialogState extends State<_UploadVideoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();

  PlatformFile? _pickedFile;
  bool _isPicking = false;
  String? _pickError;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    setState(() {
      _isPicking = true;
      _pickError = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _isPicking = false);
        return;
      }

      final file = result.files.first;
      if (_titleController.text.trim().isEmpty) {
        final dot = file.name.lastIndexOf('.');
        final base = dot > 0 ? file.name.substring(0, dot) : file.name;
        _titleController.text = base.replaceAll('_', ' ').trim();
      }
      if (!mounted) return;
      setState(() {
        _pickedFile = file;
        _isPicking = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPicking = false;
        _pickError = 'Gagal memilih video: $error';
      });
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final file = _pickedFile;
    if (file == null) {
      setState(() => _pickError = 'Pilih file video terlebih dahulu.');
      return;
    }

    Navigator.of(context).pop(
      _UploadVideoResult(
        title: _titleController.text.trim(),
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
        fileName: file.name,
        sourcePath: kIsWeb ? null : file.path,
        bytes: file.bytes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final file = _pickedFile;

    return AlertDialog(
      title: const Text('Upload Video ke Lokal'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: file != null
                        ? const Color(0xFFE8F5E9)
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: file != null
                          ? const Color(0xFFA5D6A7)
                          : const Color(0xFFD1D5DB),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            file != null
                                ? Icons.video_file_rounded
                                : Icons.cloud_upload_outlined,
                            color: file != null
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFF1E3A5F),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              file != null
                                  ? '${file.name} (${formatFileSize(file.size)})'
                                  : 'Pilih file video (MP4, MOV, MKV, dll.)',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _isPicking ? null : _pickVideo,
                        icon: _isPicking
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.folder_open_rounded, size: 17),
                        label: Text(
                          file != null ? 'Ganti Video' : 'Pilih Video',
                        ),
                      ),
                      if (_pickError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _pickError!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFFC62828),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Judul Video *',
                    hintText: 'Contoh: Demo Produk Castelube 10W40',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Judul wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _descController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan (Opsional)',
                    hintText: 'Catatan singkat mengenai isi video',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Video disalin ke penyimpanan lokal aplikasi agar dapat diputar kembali kapan saja tanpa download ulang.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1E3A5F),
          ),
          onPressed: _isPicking ? null : _submit,
          icon: const Icon(Icons.save_rounded, size: 17),
          label: const Text('Simpan Lokal'),
        ),
      ],
    );
  }
}
