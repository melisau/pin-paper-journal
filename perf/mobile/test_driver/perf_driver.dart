// Driver for integration_test/perf_test.dart. Writes the raw frame timing
// summaries to build/perf/ and a compact result file that
// scripts/perf-check.mjs compares with perf/budgets.json ("mobile-flutter").
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Map<String, num> compact(Map<String, dynamic> summary) {
  num value(String key) => (summary[key] as num?) ?? 0;
  final frames = value('frame_count');
  final missed = [value('missed_frame_build_budget_count'), value('missed_frame_rasterizer_budget_count')]
      .reduce((a, b) => a > b ? a : b);
  double round(num v) => (v * 10).round() / 10;
  return {
    'p90BuildMs': round(value('90th_percentile_frame_build_time_millis')),
    'p99BuildMs': round(value('99th_percentile_frame_build_time_millis')),
    'p90RasterMs': round(value('90th_percentile_frame_rasterizer_time_millis')),
    'worstBuildMs': round(value('worst_frame_build_time_millis')),
    // Frames that missed 16 ms in either the UI (build) or raster thread.
    'jankyFramePercent': frames == 0 ? 0 : round(missed / frames * 100),
    // Only the UI thread: the app's own Dart and widget work. This is the
    // stable signal on CI, where rasterizing is done in software.
    'buildJankPercent': frames == 0 ? 0 : round(value('missed_frame_build_budget_count') / frames * 100),
    'frames': frames,
  };
}

Future<void> main() {
  return integrationDriver(responseDataCallback: (data) async {
    if (data == null) return;
    final outDir = Directory('build/perf')..createSync(recursive: true);
    File('${outDir.path}/raw.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
    final result = <String, dynamic>{};
    for (final entry in data.entries) {
      if (entry.value is Map<String, dynamic> && (entry.value as Map).containsKey('frame_count')) {
        result[entry.key] = compact(entry.value as Map<String, dynamic>);
      }
    }
    result['startup'] = data['startup'];
    final repoResults = Directory('../perf-results')..createSync(recursive: true);
    File('${repoResults.path}/mobile-flutter.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(result));
    final skipped = (data['skipped'] as List?) ?? const [];
    if (skipped.isNotEmpty) stdout.writeln('Skipped scenarios: ${skipped.join(', ')}');
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
  });
}
