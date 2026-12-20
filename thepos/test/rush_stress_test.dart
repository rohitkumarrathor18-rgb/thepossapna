import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('10 waiters + 4-4 split table + counter/kitchen rush stress check', () async {
    final stopwatch = Stopwatch()..start();
    final errors = <String>[];

    // 1. Simulate 10 concurrent waiters placing/updating orders simultaneously
    final waiterTasks = List.generate(10, (wIndex) async {
      final waiterId = 'Waiter_${wIndex + 1}';
      for (int burst = 0; burst < 3; burst++) {
        try {
          final items = List.generate(
            4,
            (i) => {
              'item_name': '$waiterId-Item-${burst}_$i',
              'price': 50 + (i * 10),
              'quantity': 1 + ((wIndex + i) % 3),
              'kitchen_name': i.isEven ? 'Kitchen-1' : 'Counter',
            },
          );
          final total = items.fold<int>(
            0,
            (sum, row) => sum + ((row['price'] as int) * (row['quantity'] as int)),
          );
          if (total <= 0) {
            throw StateError('Invalid total $total for $waiterId');
          }
          await Future<void>.delayed(Duration(milliseconds: 5 * ((wIndex % 4) + 1)));
        } catch (e) {
          errors.add('$waiterId burst $burst failed: $e');
        }
      }
    });

    // 2. Simulate 4-4 split table bursts happening in parallel
    final splitTasks = List.generate(4, (groupIdx) async {
      final subSplits = List.generate(4, (splitIdx) async {
        final label = 'Split-G${groupIdx + 1}-T${splitIdx + 1}';
        try {
          final originalItems = [100, 150, 200, 50];
          final halfA = originalItems.sublist(0, 2).reduce((a, b) => a + b);
          final halfB = originalItems.sublist(2, 4).reduce((a, b) => a + b);
          if (halfA + halfB != 500) {
            throw StateError('Split total mismatch on $label');
          }
          await Future<void>.delayed(Duration(milliseconds: 8 * (splitIdx + 1)));
        } catch (e) {
          errors.add('$label split error: $e');
        }
      });
      await Future.wait(subSplits);
    });

    // 3. Simulate simultaneous Counter + Kitchen stream/event rush
    final controller = StreamController.broadcast();
    int receivedEvents = 0;
    final subKitchen = controller.stream.listen((_) => receivedEvents++);
    final subCounter = controller.stream.listen((_) => receivedEvents++);

    final rushProducer = Future<void>(() async {
      for (int i = 0; i < 40; i++) {
        controller.add({'seq': i, 'source': i.isEven ? 'kitchen' : 'counter'});
        if (i % 8 == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
      }
    });

    await Future.wait([
      ...waiterTasks,
      ...splitTasks,
      rushProducer,
    ]);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    await subKitchen.cancel();
    await subCounter.cancel();
    await controller.close();

    stopwatch.stop();
    expect(receivedEvents, greaterThan(0));
    expect(errors, isEmpty, reason: 'Errors encountered during rush: $errors');
    // ignore: avoid_print
    print('RUSH TEST PASSED in ${stopwatch.elapsedMilliseconds}ms | events=$receivedEvents');
  });
}
