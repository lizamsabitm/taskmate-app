import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api_service.dart';

class GroupDetailScreen extends StatefulWidget {
  final int groupId;
  const GroupDetailScreen({super.key, required this.groupId});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final _api = ApiService();
  Map? _group;
  int? _currentUserId;
  String _currentUserRole = 'MEMBER';
  bool _isLoading = true;
  String? _errorMessage;
  bool _onlyMyTasks = false;

  bool get _isGroupAdmin => _currentUserRole == 'ADMIN';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final res = await _api.getGroupDetail(widget.groupId);
      if (mounted) {
        setState(() {
          if (res is Map && res.containsKey('group')) {
            _group = res['group'];
            _currentUserId = res['currentUserId'];
            _currentUserRole = res['currentUserRole'] ?? 'MEMBER';
          } else {
            _group = res;
          }
        });
      }
    } on DioException catch (e) {
      if (mounted) {
        final msg = e.response?.data['message'] ?? e.message;
        setState(() => _errorMessage = 'Gagal memuat detail kelompok: $msg');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal memuat detail kelompok: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showTaskFormDialog({Map? existingTask}) {
    final isEdit = existingTask != null;
    final titleCtrl = TextEditingController(
      text: isEdit ? existingTask['title'] : '',
    );
    final descCtrl = TextEditingController(
      text: isEdit ? existingTask['description'] : '',
    );
    DateTime selectedDeadline = isEdit
        ? DateTime.parse(existingTask['deadline']).toLocal()
        : DateTime.now().add(const Duration(days: 2));

    final members = (_group?['members'] as List?) ?? [];
    int? rawAssigneeId = isEdit ? existingTask['assigneeId'] : null;

    // Pengaman Dropdown: pastikan assigneeId masih terdaftar di members aktif
    final bool assigneeStillMember =
        rawAssigneeId != null &&
        members.any((m) => m['user']['id'] == rawAssigneeId);
    int? selectedAssigneeId = assigneeStillMember ? rawAssigneeId : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Edit Sub-Tugas' : 'Tambah Sub-Tugas'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judul Sub-Tugas',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan / Deskripsi',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: selectedAssigneeId,
                  decoration: InputDecoration(
                    labelText: 'Penanggung Jawab (PIC)',
                    helperText: _isGroupAdmin
                        ? null
                        : 'Hanya PIC Kelompok yang dapat mengganti PIC',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Belum ditentukan'),
                    ),
                    ...members.map((m) {
                      final user = m['user'];
                      return DropdownMenuItem<int?>(
                        value: user['id'],
                        child: Text('${user['name']} (${user['nim']})'),
                      );
                    }),
                  ],
                  onChanged: _isGroupAdmin
                      ? (val) => setDialogState(() => selectedAssigneeId = val)
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.access_time, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Deadline: ${DateFormat('dd MMM yyyy').format(selectedDeadline)}',
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDeadline,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDeadline = picked);
                        }
                      },
                      child: const Text('Ubah'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.isEmpty) return;
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                try {
                  if (isEdit) {
                    final payload = <String, dynamic>{
                      'title': titleCtrl.text.trim(),
                      'description': descCtrl.text.trim(),
                      'deadline': selectedDeadline.toIso8601String(),
                    };
                    if (_isGroupAdmin) {
                      payload['assigneeId'] = selectedAssigneeId;
                    }
                    await _api.updateTask(existingTask['id'], payload);
                  } else {
                    await _api.createTask(
                      widget.groupId,
                      titleCtrl.text.trim(),
                      descCtrl.text.trim(),
                      selectedDeadline.toIso8601String(),
                      selectedAssigneeId,
                    );
                  }
                  _loadDetail();
                } on DioException catch (e) {
                  final msg =
                      e.response?.data['message'] ?? 'Gagal menyimpan tugas.';
                  messenger.showSnackBar(SnackBar(content: Text(msg)));
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCommentsSheet(Map task) async {
    final commentCtrl = TextEditingController();
    List comments = await _api.getTaskComments(task['id']);

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Diskusi: ${task['title']}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(
                          child: Text(
                            'Belum ada diskusi. Tulis catatan atau tautan hasil kerja di bawah.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: comments.length,
                          itemBuilder: (_, i) {
                            final c = comments[i];
                            final time = DateTime.parse(c['createdAt'])
                                .toLocal();
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  (c['user']['name'] as String)[0]
                                      .toUpperCase(),
                                ),
                              ),
                              title: Row(
                                children: [
                                  Text(
                                    c['user']['name'],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    DateFormat('dd MMM HH:mm').format(time),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(c['content']),
                            );
                          },
                        ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: commentCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Tulis komentar atau link tugas...',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        icon: const Icon(Icons.send),
                        onPressed: () async {
                          if (commentCtrl.text.trim().isEmpty) return;
                          final text = commentCtrl.text.trim();
                          commentCtrl.clear();
                          await _api.addTaskComment(task['id'], text);
                          final updated = await _api.getTaskComments(
                            task['id'],
                          );
                          setSheetState(() => comments = updated);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((_) => _loadDetail());
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'DONE':
        return Colors.green;
      case 'IN_PROGRESS':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'DONE':
        return 'SELESAI';
      case 'IN_PROGRESS':
        return 'PROSES';
      default:
        return 'TO DO';
    }
  }

  Color _deadlineColor(DateTime deadline, String status) {
    if (status == 'DONE') return Colors.grey;
    final diff = deadline.difference(DateTime.now()).inHours;
    if (diff < 0) return Colors.red;
    if (diff <= 24) return Colors.deepOrange;
    return Colors.black54;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Kelompok')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null || _group == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Kelompok')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _errorMessage ?? 'Data kelompok tidak ditemukan.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _loadDetail,
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final allTasks = (_group!['tasks'] as List);
    final tasks = _onlyMyTasks
        ? allTasks.where((t) => t['assigneeId'] == _currentUserId).toList()
        : allTasks;
    final members = (_group!['members'] as List);

    return Scaffold(
      appBar: AppBar(
        title: Text(_group!['name']),
        actions: [
          IconButton(
            tooltip: 'Salin Kode Undangan',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _group!['inviteCode']));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Kode ${_group!['inviteCode']} disalin!'),
                ),
              );
            },
          ),
          if (!_isGroupAdmin)
            IconButton(
              tooltip: 'Keluar Kelompok',
              icon: const Icon(Icons.exit_to_app, color: Colors.redAccent),
              onPressed: () async {
                final navigator = Navigator.of(context);
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Keluar dari Kelompok?'),
                    content: const Text(
                      'Tugas yang ditugaskan kepadamu akan dilepas sehingga PIC Kelompok dapat menunjuk pengganti.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Batal'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Keluar'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await _api.leaveGroup(widget.groupId);
                  navigator.pop();
                }
              },
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDetail,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Colors.indigo.shade50,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Mata Kuliah: ${_group!['courseName']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _isGroupAdmin
                                ? Colors.indigo
                                : Colors.grey.shade700,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _isGroupAdmin ? 'PIC Kelompok' : 'Anggota',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((_group!['description'] ?? '')
                        .toString()
                        .isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(_group!['description']),
                    ],
                    const SizedBox(height: 4),
                    Text('Kode Undangan: ${_group!['inviteCode']}'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: members.map((m) {
                        final isLeader = m['role'] == 'ADMIN';
                        return Chip(
                          avatar: Icon(
                            isLeader ? Icons.star : Icons.person,
                            size: 16,
                            color: isLeader ? Colors.amber.shade800 : null,
                          ),
                          label: Text(
                            isLeader
                                ? '${m['user']['name']} (PIC)'
                                : m['user']['name'],
                            style: const TextStyle(fontSize: 12),
                          ),
                          visualDensity: VisualDensity.compact,
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Daftar Sub-Tugas',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Semua')),
                    ButtonSegment(value: true, label: Text('Tugas Saya')),
                  ],
                  selected: {_onlyMyTasks},
                  onSelectionChanged: (val) =>
                      setState(() => _onlyMyTasks = val.first),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    _onlyMyTasks
                        ? 'Tidak ada sub-tugas yang ditugaskan kepadamu.'
                        : (_isGroupAdmin
                              ? 'Belum ada sub-tugas. Tekan tombol + untuk membagi tugas.'
                              : 'Belum ada sub-tugas dari PIC Kelompok.'),
                  ),
                ),
              )
            else
              ...tasks.map((t) {
                final deadline = DateTime.parse(t['deadline']).toLocal();
                final hasAssignee = t['assignee'] != null;
                final assigneeName = hasAssignee
                    ? t['assignee']['name']
                    : 'Belum ada PIC (Perlu ditentukan)';
                final status = t['status'] as String;
                final deleteRequested = t['deleteRequested'] == true;
                final commentCount = (t['comments'] as List?)?.length ?? 0;

                // Hak akses edit, ubah status, dan hapus
                final bool isTaskPic = t['assigneeId'] == _currentUserId;
                final bool canManageTask = _isGroupAdmin || isTaskPic;

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: deleteRequested
                        ? const BorderSide(color: Colors.redAccent, width: 1.5)
                        : BorderSide.none,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (deleteRequested)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Colors.red,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _isGroupAdmin
                                        ? 'PIC Tugas mengajukan penghapusan tugas ini.'
                                        : 'Menunggu persetujuan hapus dari PIC Kelompok.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.red,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (_isGroupAdmin) ...[
                                  TextButton(
                                    onPressed: () async {
                                      await _api.updateTask(t['id'], {
                                        'deleteRequested': false,
                                      });
                                      _loadDetail();
                                    },
                                    child: const Text(
                                      'Tolak',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () async {
                                      await _api.deleteTask(t['id']);
                                      _loadDetail();
                                    },
                                    child: const Text(
                                      'Setujui Hapus',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                t['title'],
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  decoration: status == 'DONE'
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                            if (canManageTask)
                              DropdownButton<String>(
                                value: status,
                                underline: const SizedBox(),
                                style: TextStyle(
                                  color: _statusColor(status),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'TODO',
                                    child: Text('TO DO'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'IN_PROGRESS',
                                    child: Text('PROSES'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'DONE',
                                    child: Text('SELESAI'),
                                  ),
                                ],
                                onChanged: (newStatus) async {
                                  if (newStatus != null &&
                                      newStatus != status) {
                                    await _api.updateTask(t['id'], {
                                      'status': newStatus,
                                    });
                                    _loadDetail();
                                  }
                                },
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _statusColor(status)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _statusLabel(status),
                                  style: TextStyle(
                                    color: _statusColor(status),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (canManageTask)
                              PopupMenuButton<String>(
                                onSelected: (action) async {
                                  if (action == 'edit') {
                                    _showTaskFormDialog(existingTask: t);
                                  } else if (action == 'delete') {
                                    final messenger = ScaffoldMessenger.of(
                                      context,
                                    );
                                    final res = await _api.deleteTask(t['id']);
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          res['message'] ?? 'Diproses.',
                                        ),
                                      ),
                                    );
                                    _loadDetail();
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit Tugas'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      _isGroupAdmin
                                          ? 'Hapus Tugas'
                                          : 'Ajukan Hapus Tugas',
                                      style: const TextStyle(color: Colors.red),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        if ((t['description'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            t['description'],
                            style: const TextStyle(color: Colors.black87),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              hasAssignee
                                  ? Icons.person_outline
                                  : Icons.person_off_outlined,
                              size: 15,
                              color: hasAssignee ? Colors.indigo : Colors.red,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                assigneeName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: hasAssignee
                                      ? Colors.black87
                                      : Colors.red,
                                  fontWeight: hasAssignee
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              Icons.event,
                              size: 15,
                              color: _deadlineColor(deadline, status),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat('dd MMM yyyy').format(deadline),
                              style: TextStyle(
                                fontSize: 12,
                                color: _deadlineColor(deadline, status),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: () => _showCommentsSheet(t),
                              icon: const Icon(
                                Icons.chat_bubble_outline,
                                size: 16,
                              ),
                              label: Text('$commentCount'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
      // Hanya PIC Kelompok (ADMIN) yang dapat membagi tugas baru
      floatingActionButton: _isGroupAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showTaskFormDialog(),
              icon: const Icon(Icons.add_task),
              label: const Text('Bagi Tugas'),
            )
          : null,
    );
  }
}
