const cron = require('node-cron');
const { PrismaClient } = require('@prisma/client');

const prisma = new PrismaClient();

const checkDeadlinesAndNotify = async () => {
  try {
    const now = new Date();
    const tomorrow = new Date(now.getTime() + 24 * 60 * 60 * 1000);
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    // Cari tugas yang belum selesai dan deadline-nya <= 24 jam ke depan (termasuk yang lewat tenggat)
    const urgentTasks = await prisma.task.findMany({
      where: {
        status: { not: 'DONE' },
        assigneeId: { not: null },
        deadline: { lte: tomorrow },
      },
      include: {
        group: { select: { name: true, courseName: true } },
      },
    });

    for (const task of urgentTasks) {
      const isOverdue = new Date(task.deadline) < now;
      const title = isOverdue
        ? `Terlewat Tenggat: ${task.title}`
        : `Pengingat H-1: ${task.title}`;
      const message = isOverdue
        ? `Sub-tugas pada kelompok "${task.group.name}" (${task.group.courseName}) telah melewati batas waktu.`
        : `Sub-tugas pada kelompok "${task.group.name}" (${task.group.courseName}) akan jatuh tempo dalam kurang dari 24 jam.`;

      // Cegah notifikasi ganda untuk tugas dan hari yang sama
      const alreadyNotified = await prisma.notification.findFirst({
        where: {
          userId: task.assigneeId,
          title,
          createdAt: { gte: startOfToday },
        },
      });

      if (!alreadyNotified) {
        await prisma.notification.create({
          data: {
            userId: task.assigneeId,
            title,
            message,
          },
        });
      }
    }
  } catch (error) {
    console.error('Gagal menjalankan pengecekan deadline:', error.message);
  }
};

const startReminderScheduler = () => {
  // Jalankan pengecekan setiap 1 jam sekali (menit ke-0)
  cron.schedule('0 * * * *', () => {
    console.log('[Cron] Memeriksa tenggat waktu tugas...');
    checkDeadlinesAndNotify();
  });

  // Jalankan juga 5 detik setelah server menyala agar langsung bisa diuji
  setTimeout(checkDeadlinesAndNotify, 5000);
};

module.exports = { startReminderScheduler, checkDeadlinesAndNotify };