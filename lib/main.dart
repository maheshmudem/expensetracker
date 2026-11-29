import 'package:expensetracker/app.dart';
import 'package:expensetracker/widget/custom_error_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Replace the red error box with a friendly screen, once per burst so a
  // failing list does not render dozens of copies.
  var hasShownError = false;
  ErrorWidget.builder = (FlutterErrorDetails details) {
    if (hasShownError) return const SizedBox.shrink();
    hasShownError = true;
    Future<void>.delayed(
      const Duration(seconds: 5),
      () => hasShownError = false,
    );
    return CustomErrorWidget(errorDetails: details);
  };

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(
    // Database errors must surface immediately instead of being retried.
    ProviderScope(retry: (retryCount, error) => null, child: const App()),
  );
}
