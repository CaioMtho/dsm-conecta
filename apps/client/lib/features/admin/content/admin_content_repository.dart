import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_client.dart';
import 'admin_content_models.dart';

class AdminContentRepository {
  final ApiClient _apiClient;

  const AdminContentRepository({required this._apiClient});

  Future<AdminPage<AdminCourseInfo>> listCourses({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.course,
      AdminCourseInfo.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminCourseInfo> createCourse(AdminCourseInfo item) {
    return _createResource(
      AdminContentResource.course,
      item.toCreateJson(),
      AdminCourseInfo.fromJson,
    );
  }

  Future<AdminCourseInfo> updateCourse(String id, AdminCourseInfo item) {
    return _updateResource(
      AdminContentResource.course,
      id,
      item.toUpdateJson(),
      AdminCourseInfo.fromJson,
    );
  }

  Future<AdminPage<AdminCurriculumSubject>> listCurriculum({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.curriculum,
      AdminCurriculumSubject.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminCurriculumSubject> createCurriculum(
    AdminCurriculumSubject item,
  ) {
    return _createResource(
      AdminContentResource.curriculum,
      item.toCreateJson(),
      AdminCurriculumSubject.fromJson,
    );
  }

  Future<AdminCurriculumSubject> updateCurriculum(
    String id,
    AdminCurriculumSubject item,
  ) {
    return _updateResource(
      AdminContentResource.curriculum,
      id,
      item.toUpdateJson(),
      AdminCurriculumSubject.fromJson,
    );
  }

  Future<AdminPage<AdminProject>> listProjects({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.projects,
      AdminProject.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminProject> createProject(AdminProject item) {
    return _createResource(
      AdminContentResource.projects,
      item.toCreateJson(),
      AdminProject.fromJson,
    );
  }

  Future<AdminProject> updateProject(String id, AdminProject item) {
    return _updateResource(
      AdminContentResource.projects,
      id,
      item.toUpdateJson(),
      AdminProject.fromJson,
    );
  }

  Future<AdminPage<AdminTestimonial>> listTestimonials({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.testimonials,
      AdminTestimonial.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminTestimonial> createTestimonial(AdminTestimonial item) {
    return _createResource(
      AdminContentResource.testimonials,
      item.toCreateJson(),
      AdminTestimonial.fromJson,
    );
  }

  Future<AdminTestimonial> updateTestimonial(
    String id,
    AdminTestimonial item,
  ) {
    return _updateResource(
      AdminContentResource.testimonials,
      id,
      item.toUpdateJson(),
      AdminTestimonial.fromJson,
    );
  }

  Future<AdminPage<AdminEvent>> listEvents({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.events,
      AdminEvent.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminEvent> createEvent(AdminEvent item) {
    return _createResource(
      AdminContentResource.events,
      item.toCreateJson(),
      AdminEvent.fromJson,
    );
  }

  Future<AdminEvent> updateEvent(String id, AdminEvent item) {
    return _updateResource(
      AdminContentResource.events,
      id,
      item.toUpdateJson(),
      AdminEvent.fromJson,
    );
  }

  Future<AdminPage<AdminFaq>> listFaqs({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.faqs,
      AdminFaq.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminFaq> createFaq(AdminFaq item) {
    return _createResource(
      AdminContentResource.faqs,
      item.toCreateJson(),
      AdminFaq.fromJson,
    );
  }

  Future<AdminFaq> updateFaq(String id, AdminFaq item) {
    return _updateResource(
      AdminContentResource.faqs,
      id,
      item.toUpdateJson(),
      AdminFaq.fromJson,
    );
  }

  Future<AdminPage<AdminQuizQuestion>> listQuizQuestions({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) {
    return _listResource(
      AdminContentResource.quizQuestions,
      AdminQuizQuestion.fromJson,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<AdminQuizQuestion> createQuizQuestion(AdminQuizQuestion item) {
    return _createResource(
      AdminContentResource.quizQuestions,
      item.toCreateJson(),
      AdminQuizQuestion.fromJson,
    );
  }

  Future<AdminQuizQuestion> updateQuizQuestion(
    String id,
    AdminQuizQuestion item,
  ) {
    return _updateResource(
      AdminContentResource.quizQuestions,
      id,
      item.toUpdateJson(),
      AdminQuizQuestion.fromJson,
    );
  }

  Future<Map<String, dynamic>> updateContentStatus(
    AdminContentResource resource,
    String id,
    ContentStatus status,
  ) async {
    final payload = await _apiClient.patch(
      '${resource.apiPath}/$id/status',
      data: <String, Object?>{'status': status.apiValue},
    );
    return Map<String, dynamic>.from(payload as Map);
  }

  Future<void> deleteContent(
    AdminContentResource resource,
    String id,
  ) async {
    await _apiClient.delete('${resource.apiPath}/$id');
  }

  Future<int> countPendingApproval(AdminContentResource resource) async {
    final payload = await _apiClient.get(
      resource.apiPath,
      queryParameters: <String, dynamic>{
        'status': ContentStatus.pendenteAprovacao.apiValue,
        'limit': 1,
        'offset': 0,
      },
    );
    final map = Map<String, dynamic>.from(payload as Map);
    return (map['total'] as num?)?.toInt() ?? 0;
  }

  Future<AdminPage<AdminContactMessage>> listContactMessages({
    bool? isResolved,
    int limit = 20,
    int offset = 0,
  }) async {
    final payload = await _apiClient.get(
      '/api/v1/admin/contact-messages',
      queryParameters: <String, dynamic>{
        'is_resolved': ?isResolved,
        'limit': limit,
        'offset': offset,
      },
    );
    return AdminPage<AdminContactMessage>.fromJson(
      Map<String, dynamic>.from(payload as Map),
      AdminContactMessage.fromJson,
    );
  }

  Future<AdminContactMessage> resolveContactMessage(
    String id, {
    required bool isResolved,
  }) async {
    final payload = await _apiClient.patch(
      '/api/v1/admin/contact-messages/$id/resolve',
      data: <String, Object?>{'is_resolved': isResolved},
    );
    return AdminContactMessage.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<AdminPage<AdminManagedUser>> listUsers({
    int limit = 20,
    int offset = 0,
  }) async {
    final payload = await _apiClient.get(
      '/api/v1/admin/users',
      queryParameters: <String, dynamic>{
        'limit': limit,
        'offset': offset,
      },
    );
    return AdminPage<AdminManagedUser>.fromJson(
      Map<String, dynamic>.from(payload as Map),
      AdminManagedUser.fromJson,
    );
  }

  Future<AdminManagedUser> createUser(AdminUserCreateRequest request) async {
    final payload = await _apiClient.post(
      '/api/v1/admin/users',
      data: request.toJson(),
    );
    return AdminManagedUser.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<AdminManagedUser> updateUser(
    String id,
    AdminUserUpdateRequest request,
  ) async {
    final payload = await _apiClient.patch(
      '/api/v1/admin/users/$id',
      data: request.toJson(),
    );
    return AdminManagedUser.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<AdminPage<T>> _listResource<T>(
    AdminContentResource resource,
    T Function(Map<String, dynamic>) itemParser, {
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    final payload = await _apiClient.get(
      resource.apiPath,
      queryParameters: <String, dynamic>{
        if (status != null) 'status': status.apiValue,
        'limit': limit,
        'offset': offset,
      },
    );
    return AdminPage<T>.fromJson(
      Map<String, dynamic>.from(payload as Map),
      itemParser,
    );
  }

  Future<T> _createResource<T>(
    AdminContentResource resource,
    Map<String, dynamic> body,
    T Function(Map<String, dynamic>) parser,
  ) async {
    final payload = await _apiClient.post(resource.apiPath, data: body);
    return parser(Map<String, dynamic>.from(payload as Map));
  }

  Future<T> _updateResource<T>(
    AdminContentResource resource,
    String id,
    Map<String, dynamic> body,
    T Function(Map<String, dynamic>) parser,
  ) async {
    final payload = await _apiClient.put(
      '${resource.apiPath}/$id',
      data: body,
    );
    return parser(Map<String, dynamic>.from(payload as Map));
  }
}

final adminContentRepositoryProvider = Provider<AdminContentRepository>((ref) {
  return AdminContentRepository(apiClient: ref.watch(apiClientProvider));
});
