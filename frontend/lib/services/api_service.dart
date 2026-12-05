import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = kIsWeb
      ? 'http://localhost:3000/api'
      : 'http://192.168.18.21:3000/api';
  late final Dio _dio;

  ApiService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final prefs = await SharedPreferences.getInstance();
          final token = prefs.getString('token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
      ),
    );
  }

  // --- AUTH ---
  Future register(
    String name,
    String nim,
    String email,
    String password,
  ) async {
    final res = await _dio.post(
      '/auth/register',
      data: {'name': name, 'nim': nim, 'email': email, 'password': password},
    );
    return Map.from(res.data);
  }

  Future login(String email, String password) async {
    final res = await _dio.post(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', res.data['token']);
    await prefs.setString('userName', res.data['user']['name']);
    await prefs.setInt('userId', res.data['user']['id']);
    return Map.from(res.data);
  }

  Future logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  // --- GROUPS ---
  Future getGroups() async {
    final res = await _dio.get('/groups');
    return List.from(res.data['groups']);
  }

  Future createGroup(
    String name,
    String courseName,
    String description,
    String deadlineIso,
  ) async {
    final res = await _dio.post(
      '/groups',
      data: {
        'name': name,
        'courseName': courseName,
        'description': description,
        'deadline': deadlineIso,
      },
    );
    return Map.from(res.data);
  }

  Future joinGroup(String inviteCode) async {
    final res = await _dio.post(
      '/groups/join',
      data: {'inviteCode': inviteCode},
    );
    return Map.from(res.data);
  }

  Future getGroupDetail(int groupId) async {
    final res = await _dio.get('/groups/$groupId');
    return Map.from(res.data);
  }

  Future leaveGroup(int groupId) async {
    await _dio.delete('/groups/$groupId/leave');
  }

  // --- TASKS & COMMENTS ---
  Future createTask(
    int groupId,
    String title,
    String description,
    String deadlineIso,
    int? assigneeId,
  ) async {
    final res = await _dio.post(
      '/groups/$groupId/tasks',
      data: {
        'title': title,
        'description': description,
        'deadline': deadlineIso,
        'assigneeId': assigneeId,
      },
    );
    return Map.from(res.data);
  }

  Future updateTask(int taskId, Map data) async {
    final res = await _dio.patch('/tasks/$taskId', data: data);
    return Map.from(res.data);
  }

  Future deleteTask(int taskId) async {
    final res = await _dio.delete('/tasks/$taskId');
    return Map.from(res.data);
  }

  Future getTaskComments(int taskId) async {
    final res = await _dio.get('/tasks/$taskId/comments');
    return List.from(res.data['comments']);
  }

  Future addTaskComment(int taskId, String content) async {
    final res = await _dio.post(
      '/tasks/$taskId/comments',
      data: {'content': content},
    );
    return Map.from(res.data);
  }

  // --- NOTIFICATIONS ---
  Future getNotifications() async {
    final res = await _dio.get('/notifications');
    return Map.from(res.data);
  }

  Future markAllNotificationsRead() async {
    await _dio.patch('/notifications/read-all');
  }

  Future triggerDeadlineCheck() async {
    await _dio.post('/notifications/check-deadlines');
  }
}
