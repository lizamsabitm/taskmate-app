const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { PrismaClient } = require('@prisma/client');
const authMiddleware = require('../middleware/auth');
const { checkDeadlinesAndNotify } = require('../services/reminderService');

const router = express.Router();
const prisma = new PrismaClient();

const generateInviteCode = () => {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let code = 'KLP-';
  for (let i = 0; i < 4; i++) {
    code += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return code;
};

// ==========================================
// 1. AUTENTIKASI
// ==========================================

router.post('/auth/register', async (req, res) => {
  try {
    const { name, nim, email, password } = req.body;
    if (!name || !nim || !email || !password) {
      return res.status(400).json({ message: 'Semua field wajib diisi.' });
    }

    const existingUser = await prisma.user.findFirst({
      where: { OR: [{ email }, { nim }] },
    });
    if (existingUser) {
      return res.status(400).json({ message: 'Email atau NIM sudah terdaftar.' });
    }

    const hashedPassword = await bcrypt.hash(password, 10);
    const user = await prisma.user.create({
      data: { name, nim, email, password: hashedPassword },
    });

    res.status(201).json({
      message: 'Registrasi berhasil!',
      user: { id: user.id, name: user.name, nim: user.nim, email: user.email },
    });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mendaftar.', error: error.message });
  }
});

router.post('/auth/login', async (req, res) => {
  try {
    const { email, password } = req.body;
    const user = await prisma.user.findUnique({ where: { email } });
    if (!user) {
      return res.status(401).json({ message: 'Email atau password salah.' });
    }

    const isMatch = await bcrypt.compare(password, user.password);
    if (!isMatch) {
      return res.status(401).json({ message: 'Email atau password salah.' });
    }

    const token = jwt.sign(
      { id: user.id, email: user.email, name: user.name },
      process.env.JWT_SECRET,
      { expiresIn: '7d' }
    );

    res.json({
      message: 'Login berhasil!',
      token,
      user: { id: user.id, name: user.name, nim: user.nim, email: user.email },
    });
  } catch (error) {
    res.status(500).json({ message: 'Gagal login.', error: error.message });
  }
});

// ==========================================
// 2. MANAJEMEN KELOMPOK
// ==========================================

router.get('/groups', authMiddleware, async (req, res) => {
  try {
    const memberships = await prisma.groupMember.findMany({
      where: { userId: req.user.id },
      include: {
        group: {
          include: {
            _count: { select: { members: true, tasks: true } },
            tasks: { select: { status: true, assigneeId: true } },
          },
        },
      },
      orderBy: { group: { deadline: 'asc' } },
    });

    const groups = memberships.map((m) => {
      const totalTasks = m.group.tasks.length;
      const doneTasks = m.group.tasks.filter((t) => t.status === 'DONE').length;
      const myPendingTasks = m.group.tasks.filter(
        (t) => t.assigneeId === req.user.id && t.status !== 'DONE'
      ).length;
      const progress = totalTasks === 0 ? 0 : Math.round((doneTasks / totalTasks) * 100);

      return {
        id: m.group.id,
        name: m.group.name,
        courseName: m.group.courseName,
        description: m.group.description,
        inviteCode: m.group.inviteCode,
        deadline: m.group.deadline,
        role: m.role,
        memberCount: m.group._count.members,
        taskCount: totalTasks,
        doneCount: doneTasks,
        myPendingTasks,
        progress,
      };
    });

    res.json({ groups });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mengambil daftar kelompok.', error: error.message });
  }
});

router.post('/groups', authMiddleware, async (req, res) => {
  try {
    const { name, courseName, description, deadline } = req.body;
    if (!name || !courseName || !deadline) {
      return res.status(400).json({ message: 'Nama kelompok, mata kuliah, dan deadline wajib diisi.' });
    }

    const inviteCode = generateInviteCode();
    const group = await prisma.group.create({
      data: {
        name,
        courseName,
        description: description || '',
        inviteCode,
        deadline: new Date(deadline),
        members: {
          create: {
            userId: req.user.id,
            role: 'ADMIN',
          },
        },
      },
    });

    res.status(201).json({ message: 'Kelompok berhasil dibuat!', group });
  } catch (error) {
    res.status(500).json({ message: 'Gagal membuat kelompok.', error: error.message });
  }
});

router.post('/groups/join', authMiddleware, async (req, res) => {
  try {
    const { inviteCode } = req.body;
    if (!inviteCode) {
      return res.status(400).json({ message: 'Kode undangan wajib diisi.' });
    }

    const group = await prisma.group.findUnique({
      where: { inviteCode: inviteCode.trim().toUpperCase() },
    });
    if (!group) {
      return res.status(404).json({ message: 'Kode undangan tidak ditemukan.' });
    }

    const existingMember = await prisma.groupMember.findUnique({
      where: { userId_groupId: { userId: req.user.id, groupId: group.id } },
    });
    if (existingMember) {
      return res.status(400).json({ message: 'Kamu sudah tergabung di kelompok ini.' });
    }

    await prisma.groupMember.create({
      data: {
        userId: req.user.id,
        groupId: group.id,
        role: 'MEMBER',
      },
    });

    res.json({ message: `Berhasil bergabung ke ${group.name}!`, group });
  } catch (error) {
    res.status(500).json({ message: 'Gagal bergabung ke kelompok.', error: error.message });
  }
});

router.get('/groups/:id', authMiddleware, async (req, res) => {
  try {
    const groupId = parseInt(req.params.id);
    const group = await prisma.group.findUnique({
      where: { id: groupId },
      include: {
        members: {
          include: {
            user: { select: { id: true, name: true, nim: true, email: true } },
          },
        },
        tasks: {
          include: {
            assignee: { select: { id: true, name: true, nim: true } },
            creator: { select: { id: true, name: true } },
            _count: { select: { comments: true } },
          },
          orderBy: { deadline: 'asc' },
        },
      },
    });

    if (!group) {
      return res.status(404).json({ message: 'Kelompok tidak ditemukan.' });
    }

    res.json({ group, currentUserId: req.user.id });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mengambil detail kelompok.', error: error.message });
  }
});

// Keluar dari kelompok
router.delete('/groups/:id/leave', authMiddleware, async (req, res) => {
  try {
    const groupId = parseInt(req.params.id);
    await prisma.groupMember.delete({
      where: { userId_groupId: { userId: req.user.id, groupId } },
    });
    res.json({ message: 'Berhasil keluar dari kelompok.' });
  } catch (error) {
    res.status(500).json({ message: 'Gagal keluar dari kelompok.', error: error.message });
  }
});

// ==========================================
// 3. MANAJEMEN SUB-TUGAS & KOMENTAR
// ==========================================

router.post('/groups/:id/tasks', authMiddleware, async (req, res) => {
  try {
    const groupId = parseInt(req.params.id);
    const { title, description, deadline, assigneeId } = req.body;

    if (!title || !deadline) {
      return res.status(400).json({ message: 'Judul tugas dan deadline wajib diisi.' });
    }

    const task = await prisma.task.create({
      data: {
        title,
        description: description || '',
        deadline: new Date(deadline),
        groupId,
        assigneeId: assigneeId ? parseInt(assigneeId) : null,
        creatorId: req.user.id,
      },
      include: {
        assignee: { select: { id: true, name: true, nim: true } },
        group: { select: { name: true } },
      },
    });

    // Kirim notifikasi langsung jika tugas ditugaskan ke orang lain
    if (task.assigneeId && task.assigneeId !== req.user.id) {
      await prisma.notification.create({
        data: {
          userId: task.assigneeId,
          title: 'Tugas Baru Diberikan',
          message: `${req.user.name} menugaskanmu "${task.title}" di kelompok ${task.group.name}.`,
        },
      });
    }

    res.status(201).json({ message: 'Tugas berhasil ditambahkan!', task });
  } catch (error) {
    res.status(500).json({ message: 'Gagal menambahkan tugas.', error: error.message });
  }
});

router.patch('/tasks/:taskId', authMiddleware, async (req, res) => {
  try {
    const taskId = parseInt(req.params.taskId);
    const { status, assigneeId, title, description, deadline } = req.body;

    const updateData = {};
    if (status) updateData.status = status;
    if (assigneeId !== undefined) updateData.assigneeId = assigneeId ? parseInt(assigneeId) : null;
    if (title) updateData.title = title;
    if (description !== undefined) updateData.description = description;
    if (deadline) updateData.deadline = new Date(deadline);

    const task = await prisma.task.update({
      where: { id: taskId },
      data: updateData,
      include: {
        assignee: { select: { id: true, name: true, nim: true } },
      },
    });

    res.json({ message: 'Tugas berhasil diperbarui!', task });
  } catch (error) {
    res.status(500).json({ message: 'Gagal memperbarui tugas.', error: error.message });
  }
});

router.delete('/tasks/:taskId', authMiddleware, async (req, res) => {
  try {
    const taskId = parseInt(req.params.taskId);
    await prisma.task.delete({ where: { id: taskId } });
    res.json({ message: 'Tugas berhasil dihapus.' });
  } catch (error) {
    res.status(500).json({ message: 'Gagal menghapus tugas.', error: error.message });
  }
});

// Ambil komentar pada 1 sub-tugas
router.get('/tasks/:taskId/comments', authMiddleware, async (req, res) => {
  try {
    const taskId = parseInt(req.params.taskId);
    const comments = await prisma.taskComment.findMany({
      where: { taskId },
      include: {
        user: { select: { id: true, name: true, nim: true } },
      },
      orderBy: { createdAt: 'asc' },
    });
    res.json({ comments });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mengambil komentar.', error: error.message });
  }
});

// Tambah komentar pada 1 sub-tugas
router.post('/tasks/:taskId/comments', authMiddleware, async (req, res) => {
  try {
    const taskId = parseInt(req.params.taskId);
    const { content } = req.body;
    if (!content || !content.trim()) {
      return res.status(400).json({ message: 'Komentar tidak boleh kosong.' });
    }

    const comment = await prisma.taskComment.create({
      data: {
        content: content.trim(),
        taskId,
        userId: req.user.id,
      },
      include: {
        user: { select: { id: true, name: true, nim: true } },
      },
    });

    res.status(201).json({ message: 'Komentar terkirim!', comment });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mengirim komentar.', error: error.message });
  }
});

// ==========================================
// 4. NOTIFIKASI & PENGINGAT DEADLINE
// ==========================================

router.get('/notifications', authMiddleware, async (req, res) => {
  try {
    const notifications = await prisma.notification.findMany({
      where: { userId: req.user.id },
      orderBy: { createdAt: 'desc' },
      take: 30,
    });
    const unreadCount = notifications.filter((n) => !n.isRead).length;
    res.json({ notifications, unreadCount });
  } catch (error) {
    res.status(500).json({ message: 'Gagal mengambil notifikasi.', error: error.message });
  }
});

router.patch('/notifications/read-all', authMiddleware, async (req, res) => {
  try {
    await prisma.notification.updateMany({
      where: { userId: req.user.id, isRead: false },
      data: { isRead: true },
    });
    res.json({ message: 'Semua notifikasi ditandai sudah dibaca.' });
  } catch (error) {
    res.status(500).json({ message: 'Gagal memperbarui notifikasi.', error: error.message });
  }
});

// Trigger manual pengecekan pengingat deadline (berguna untuk pengujian)
router.post('/notifications/check-deadlines', authMiddleware, async (req, res) => {
  await checkDeadlinesAndNotify();
  res.json({ message: 'Pengecekan deadline selesai dijalankan.' });
});

module.exports = router;