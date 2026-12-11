import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/templates/data/drift_template_repository.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Favourite template storage.
final templateRepositoryProvider = Provider<TemplateRepository>(
  (ref) => DriftTemplateRepository(ref.watch(appDatabaseProvider)),
);

/// Favourite templates in display order.
final templatesProvider = StreamProvider<List<TransactionTemplate>>(
  (ref) => ref.watch(templateRepositoryProvider).watchTemplates(),
);
