import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';

void main() {
  group('VolunteerTask Models Tests', () {
    test('parses saved sample volunteer_tasks_list.json cleanly', () {
      final file = File('../../docs/api_samples/volunteer_tasks_list.json');
      if (file.existsSync()) {
        final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final page = VolunteerTaskListPage.fromJson(json);

        expect(page.pagination.page, equals(1));
        expect(page.pagination.limit, equals(20));
        expect(page.pagination.totalRecords, equals(0));
        expect(page.data, isEmpty);
      }
    });

    test('parses full VolunteerTask JSON matching backend response', () {
      final sampleJson = <String, dynamic>{
        'dispatch_id': '4c267ad7-1b03-4f24-9b5a-736a512c1b82',
        'application_id': '8e727526-a67b-4bb2-b5e1-c4f42d2a4401',
        'ticket_id': 'RAAH-2026-0042',
        'dispatch_status': 'ASSIGNED',
        'workflow_status': 'ASSIGNED',
        'applicant_name': 'Zainab Bibi',
        'applicant_phone': '03001234567',
        'location': 'Orangi Town, Sector 11-A, Karachi',
        'crisis_type': 'food',
        'family_size': 5,
        'severity_level': 'HIGH',
        'severity_score': 8.5,
        'time_sensitivity': 'IMMEDIATE',
        'recommended_action_plan': 'Deliver 1-month dry ration pack to household.',
        'recommended_resource': 'Food ration hamper (flour, oil, pulses)',
        'volunteer_instruction': 'Call before visiting; applicant has mobility issues.',
        'assigned_at': '2026-12-03T10:00:00Z',
        'started_at': null,
        'delivery_submitted_at': null,
        'delivery_note': null,
        'proof_url': null,
        'verification_note': null,
        'completed_at': null,
      };

      final task = VolunteerTask.fromJson(sampleJson);

      expect(task.dispatchId, equals('4c267ad7-1b03-4f24-9b5a-736a512c1b82'));
      expect(task.applicationId, equals('8e727526-a67b-4bb2-b5e1-c4f42d2a4401'));
      expect(task.ticketId, equals('RAAH-2026-0042'));
      expect(task.dispatchStatus, equals(VolunteerTaskStatus.assigned));
      expect(task.workflowStatus, equals('ASSIGNED'));
      expect(task.applicantName, equals('Zainab Bibi'));
      expect(task.applicantPhone, equals('03001234567'));
      expect(task.location, equals('Orangi Town, Sector 11-A, Karachi'));
      expect(task.crisisType, equals('food'));
      expect(task.familySize, equals(5));
      expect(task.severityLevel, equals('HIGH'));
      expect(task.severityScore, equals(8.5));
      expect(task.timeSensitivity, equals('IMMEDIATE'));
      expect(task.recommendedActionPlan,
          equals('Deliver 1-month dry ration pack to household.'));
      expect(task.recommendedResource,
          equals('Food ration hamper (flour, oil, pulses)'));
      expect(task.volunteerInstruction,
          equals('Call before visiting; applicant has mobility issues.'));
      expect(task.canStart, isTrue);
      expect(task.canSubmitCompletion, isTrue);
      expect(task.isInProgress, isFalse);
      expect(task.isSubmitted, isFalse);
      expect(task.isCompleted, isFalse);
      expect(task.reopenReason, isNull);

      final serialized = task.toJson();
      expect(serialized['ticket_id'], equals('RAAH-2026-0042'));
      expect(serialized['dispatch_status'], equals('ASSIGNED'));
    });

    test('verifies lifecycle states and computed properties', () {
      final now = DateTime.now();

      // IN_PROGRESS task
      final inProgressTask = VolunteerTask(
        dispatchId: 'disp-1',
        applicationId: 'app-1',
        ticketId: 'RAAH-2026-001',
        dispatchStatus: VolunteerTaskStatus.inProgress,
        workflowStatus: 'IN_PROGRESS',
        assignedAt: now,
        startedAt: now,
      );
      expect(inProgressTask.canStart, isFalse);
      expect(inProgressTask.canSubmitCompletion, isTrue);
      expect(inProgressTask.isInProgress, isTrue);

      // DELIVERY_SUBMITTED task
      final submittedTask = inProgressTask.copyWith(
        dispatchStatus: VolunteerTaskStatus.deliverySubmitted,
        workflowStatus: 'DELIVERY_SUBMITTED',
        deliverySubmittedAt: now,
        deliveryNote: 'Package delivered to family at door.',
        proofUrl: 'https://storage.raahai.org/proofs/p1.jpg',
      );
      expect(submittedTask.canStart, isFalse);
      expect(submittedTask.canSubmitCompletion, isFalse);
      expect(submittedTask.isSubmitted, isTrue);

      // Reopened task with verification note
      final reopenedTask = inProgressTask.copyWith(
        dispatchStatus: VolunteerTaskStatus.inProgress,
        verificationNote: 'Proof photo is blurry; please retake with beneficiary receipt.',
      );
      expect(reopenedTask.reopenReason,
          equals('Proof photo is blurry; please retake with beneficiary receipt.'));

      // COMPLETED task
      final completedTask = submittedTask.copyWith(
        dispatchStatus: VolunteerTaskStatus.completed,
        workflowStatus: 'COMPLETED',
        completedAt: now,
      );
      expect(completedTask.isCompleted, isTrue);
      expect(completedTask.canStart, isFalse);
      expect(completedTask.canSubmitCompletion, isFalse);
    });

    test('VolunteerTaskStatus enum mappings', () {
      expect(VolunteerTaskStatus.fromApi('ASSIGNED'),
          equals(VolunteerTaskStatus.assigned));
      expect(VolunteerTaskStatus.fromApi('IN_PROGRESS'),
          equals(VolunteerTaskStatus.inProgress));
      expect(VolunteerTaskStatus.fromApi('DELIVERY_SUBMITTED'),
          equals(VolunteerTaskStatus.deliverySubmitted));
      expect(VolunteerTaskStatus.fromApi('COMPLETED'),
          equals(VolunteerTaskStatus.completed));
      expect(VolunteerTaskStatus.fromApi('REASSIGNED'),
          equals(VolunteerTaskStatus.reassigned));
      expect(VolunteerTaskStatus.fromApi('CANCELLED'),
          equals(VolunteerTaskStatus.cancelled));

      expect(VolunteerTaskStatus.assigned.toApi(), equals('ASSIGNED'));
      expect(VolunteerTaskStatus.inProgress.toApi(), equals('IN_PROGRESS'));
      expect(VolunteerTaskStatus.deliverySubmitted.toApi(),
          equals('DELIVERY_SUBMITTED'));
      expect(VolunteerTaskStatus.completed.toApi(), equals('COMPLETED'));
    });

    test('VolunteerTaskListFilter and SubmitCompletionInput serialization', () {
      const filter = VolunteerTaskListFilter(
        status: VolunteerTaskStatus.assigned,
        page: 2,
        limit: 10,
      );
      final queryParams = filter.toQueryParameters();
      expect(queryParams['page'], equals(2));
      expect(queryParams['limit'], equals(10));
      expect(queryParams['status'], equals('ASSIGNED'));

      const submitInput = SubmitCompletionInput(
        deliveryNote: 'Ration box handed to head of family.',
        proofUrl: 'https://storage.raahai.org/proofs/123.jpg',
      );
      final json = submitInput.toJson();
      expect(json['delivery_note'],
          equals('Ration box handed to head of family.'));
      expect(json['proof_url'],
          equals('https://storage.raahai.org/proofs/123.jpg'));
    });
  });
}
