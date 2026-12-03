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
  bool _isLoading = true;
  String? _errorMessage;
  bool _onlyMyTasks = false;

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
          } else {
            _group = res;
          }
        });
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
    int? selectedAssigneeId = isEdit ? existingTask['assigneeId'] : null;
    final members = (_group?['members'] as List?) ?? [];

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
                  decoration: const InputDecoration(
                    labelText: 'Penanggung Jawab (PIC)',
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
                  onChanged: (val) =>
                      setDialogState(() => selectedAssigneeId = val),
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
                Navigator.pop(ctx);
                if (isEdit) {
                  await _api.updateTask(existingTask['id'], {
                    'title': titleCtrl.text.trim(),
                    'description': descCtrl.text.trim(),
                    'deadline': selectedDeadline.toIso8601String(),
                    'assigneeId': selectedAssigneeId,
                  });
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
                    'Kamu dapat bergabung kembali menggunakan kode undangan.',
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
                    Text(
                      'Mata Kuliah: ${_group!['courseName']}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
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
                        return Chip(
                          avatar: const Icon(Icons.person, size: 16),
                          label: Text(
                            m['user']['name'],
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
                        : 'Belum ada sub-tugas. Tekan tombol + untuk membagi tugas.',
                  ),
                ),
              )
            else
              ...tasks.map((t) {
                final deadline = DateTime.parse(t['deadline']).toLocal();
                final assigneeName = t['assignee'] != null
                    ? t['assignee']['name']
                    : 'Belum ada PIC';
                final status = t['status'] as String;
                final commentCount = t['_count']?['comments'] ?? 0;

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                                if (newStatus != null && newStatus != status) {
                                  await _api.updateTask(t['id'], {
                                    'status': newStatus,
                                  });
                                  _loadDetail();
                                }
                              },
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) async {
                                if (action == 'edit') {
                                  _showTaskFormDialog(existingTask: t);
                                } else if (action == 'delete') {
                                  await _api.deleteTask(t['id']);
                                  _loadDetail();
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit Tugas'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Hapus Tugas',
                                    style: TextStyle(color: Colors.red),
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
                            const Icon(
                              Icons.person_outline,
                              size: 15,
                              color: Colors.indigo,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              assigneeName,
                              style: const TextStyle(fontSize: 12),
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
                            const Spacer(),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showTaskFormDialog(),
        icon: const Icon(Icons.add_task),
        label: const Text('Bagi Tugas'),
      ),
    );
  }
}
