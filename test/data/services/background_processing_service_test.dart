import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/services/background_processing_channel.dart';
import 'package:fusionreflow/data/services/background_processing_service.dart';

const _channel = MethodChannel(BackgroundProcessingChannel.name);

void _handle(Future<Object?>? Function(MethodCall call) handler) {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, handler);
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );
}

void main() {
  test('invokes channel methods with expected arguments', () async {
    final calls = <MethodCall>[];
    _handle((call) async {
      calls.add(call);
      return switch (call.method) {
        BackgroundProcessingChannel.methodRequestNotificationPermission => true,
        BackgroundProcessingChannel.methodConsumePendingBookId => 'book-1',
        BackgroundProcessingChannel.methodIsPowerSaveMode => true,
        _ => null,
      };
    });

    final service = BackgroundProcessingService(isAndroid: () => true);
    expect(await service.requestNotificationPermission(), isTrue);
    await service.updateProgress(
      title: 'Book',
      statusText: 'Converting',
      done: 1,
      total: 3,
      cancellable: true,
      cancelLabel: 'Cancel',
    );
    await service.notifyCompleted(
      bookId: 'book-1',
      title: 'Book',
      header: 'Ready',
    );
    await service.notifyFailed(
      title: 'Book',
      header: 'Failed',
      message: 'Bad file',
    );
    await service.stop();
    expect(await service.consumePendingBookId(), 'book-1');
    expect(await service.isPowerSaveMode(), isTrue);

    expect(calls.map((c) => c.method).toList(), [
      BackgroundProcessingChannel.methodRequestNotificationPermission,
      BackgroundProcessingChannel.methodUpdateProgress,
      BackgroundProcessingChannel.methodNotifyCompleted,
      BackgroundProcessingChannel.methodNotifyFailed,
      BackgroundProcessingChannel.methodStop,
      BackgroundProcessingChannel.methodConsumePendingBookId,
      BackgroundProcessingChannel.methodIsPowerSaveMode,
    ]);
    expect(calls[1].arguments, {
      'title': 'Book',
      'statusText': 'Converting',
      'done': 1,
      'total': 3,
      'cancellable': true,
      'cancelLabel': 'Cancel',
    });
  });

  test('dispatches incoming cancel and openBook events', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final service = BackgroundProcessingService(isAndroid: () => true);
    var cancelCount = 0;
    final opened = <String>[];

    service.setEventHandlers(
      onCancelRequested: () => cancelCount++,
      onOpenBook: opened.add,
    );
    addTearDown(service.setEventHandlers);

    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    await messenger.handlePlatformMessage(
      BackgroundProcessingChannel.name,
      codec.encodeMethodCall(
        const MethodCall(BackgroundProcessingChannel.methodOnCancelRequested),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      BackgroundProcessingChannel.name,
      codec.encodeMethodCall(
        const MethodCall(BackgroundProcessingChannel.methodOnOpenBook, {
          'bookId': 'b-42',
        }),
      ),
      (_) {},
    );

    expect(cancelCount, 1);
    expect(opened, ['b-42']);
  });

  test('is a safe no-op on non-Android platforms', () async {
    final service = BackgroundProcessingService(isAndroid: () => false);
    expect(await service.requestNotificationPermission(), isTrue);
    await service.updateProgress(
      title: 'T',
      statusText: 'S',
      done: 0,
      total: 0,
      cancellable: false,
    );
    await service.notifyCompleted(bookId: '1', title: 'T', header: 'H');
    await service.notifyFailed(title: 'T', header: 'H');
    await service.stop();
    expect(await service.consumePendingBookId(), isNull);
    expect(await service.isPowerSaveMode(), isFalse);
  });

  test('handles MissingPluginException gracefully', () async {
    _handle((_) async => throw MissingPluginException());
    final service = BackgroundProcessingService(isAndroid: () => true);
    expect(await service.requestNotificationPermission(), isTrue);
    await service.updateProgress(
      title: 'T',
      statusText: 'S',
      done: 0,
      total: 0,
      cancellable: false,
    );
    await service.notifyCompleted(bookId: '1', title: 'T', header: 'H');
    await service.notifyFailed(title: 'T', header: 'H');
    await service.stop();
    expect(await service.consumePendingBookId(), isNull);
    expect(await service.isPowerSaveMode(), isFalse);
  });
}
