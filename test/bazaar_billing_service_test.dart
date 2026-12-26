import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/bazaar_billing_service.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'support/memory_secure_local_cipher.dart';
import 'package:shared_preferences/shared_preferences.dart';

VerifiedPurchase verifiedPurchase({
  String id = 'credit_10',
  String token = 'verified-token',
  String package = BazaarBillingService.packageName,
  String signature = 'verified-by-sdk',
  bool purchased = true,
}) => VerifiedPurchase(
  productId: id,
  purchaseToken: token,
  packageName: package,
  signature: signature,
  purchased: purchased,
);

class FakeGateway implements BazaarGateway {
  FakeGateway({this.consumeSucceeds = true, this.connectFails = false});
  bool consumeSucceeds, connectFails;
  int connects = 0, purchases = 0, consumes = 0, disconnects = 0;
  VerifiedPurchase next = verifiedPurchase();
  List<VerifiedPurchase> inventory = [];
  PlatformException? purchaseError;
  Completer<void>? purchaseGate;

  @override
  Future<void> connect(
    String publicKey, {
    required void Function() onDisconnected,
  }) async {
    connects++;
    if (connectFails)
      throw PlatformException(
        code: 'PAYMENT_CONNECTION_IS_NOT_CONNECTED',
        message: 'sensitive platform detail',
      );
  }

  @override
  Future<VerifiedPurchase> purchase(String productId) async {
    purchases++;
    if (purchaseGate != null) await purchaseGate!.future;
    if (purchaseError != null) throw purchaseError!;
    return next;
  }

  @override
  Future<List<VerifiedPurchase>> purchasedProducts() async => inventory;
  @override
  Future<List<ShopProduct>> products(List<String> ids) async => CreditCatalog
      .products
      .map((product) => ShopProduct(product, 'قیمت آزمایشی بازار'))
      .toList();
  @override
  Future<bool> consume(String token) async {
    consumes++;
    return consumeSucceeds;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EducationStore.secureCipherOverride = MemorySecureLocalCipher();
  });
  Future<(EducationStore, FakeGateway, BazaarBillingService)> setup({
    bool consume = true,
  }) async {
    final store = await EducationStore.open();
    final gateway = FakeGateway(consumeSucceeds: consume);
    return (
      store,
      gateway,
      BazaarBillingService(
        store,
        gateway: gateway,
        publicKey: 'test-public-key',
        catalogConfirmed: true,
        supportedPlatform: true,
      ),
    );
  }

  test(
    'missing key or unconfirmed catalog never connects or purchases',
    () async {
      final store = await EducationStore.open();
      final gateway = FakeGateway();
      final service = BazaarBillingService(
        store,
        gateway: gateway,
        publicKey: '',
        catalogConfirmed: true,
        supportedPlatform: true,
      );
      await expectLater(
        service.buy('credit_10'),
        throwsA(isA<BillingException>()),
      );
      expect(gateway.connects, 0);
      expect(gateway.purchases, 0);
      final unconfirmed = BazaarBillingService(
        store,
        gateway: gateway,
        publicKey: 'key',
        catalogConfirmed: false,
        supportedPlatform: true,
      );
      expect(unconfirmed.isConfigured, isFalse);
      expect(unconfirmed.configurationMessage, contains('تأیید نشده'));
    },
  );

  test('valid purchase persists balance before consumption', () async {
    final (store, gateway, service) = await setup();
    final result = await service.buy('credit_10');
    expect(result.credited, 1);
    expect(result.consumptionPending, isFalse);
    expect(store.credits, 105);
    expect(store.creditHistory.first['kind'], 'purchase');
    expect(store.creditHistory, hasLength(2));
    expect(gateway.consumes, 1);
    expect((await EducationStore.open(preferences: store.prefs)).credits, 105);
  });

  test(
    'failed consumption keeps credit; restore retries without double credit',
    () async {
      final (store, gateway, service) = await setup(consume: false);
      expect((await service.buy('credit_10')).consumptionPending, isTrue);
      expect(store.credits, 105);
      gateway.inventory = [verifiedPurchase()];
      final first = await service.restorePurchases();
      expect(first.alreadyCredited, 1);
      expect(first.consumptionPending, isTrue);
      gateway.consumeSucceeds = true;
      final second = await service.restorePurchases();
      expect(second.credited, 0);
      expect(second.consumptionPending, isFalse);
      expect(store.credits, 105);
      expect(gateway.consumes, 3);
    },
  );

  test('uncertain purchase requires restore after store recreation', () async {
    final (store, gateway, service) = await setup();
    gateway.purchaseError = PlatformException(
      code: 'PURCHASE_RESULT_UNKNOWN',
      message: 'raw platform details',
    );

    await expectLater(
      service.buy('credit_10'),
      throwsA(isA<BillingException>()),
    );
    expect(store.purchaseRecoveryRequired, isTrue);

    final reopenedStore = await EducationStore.open(preferences: store.prefs);
    final reopenedService = BazaarBillingService(
      reopenedStore,
      gateway: gateway,
      publicKey: 'test-public-key',
      catalogConfirmed: true,
      supportedPlatform: true,
    );
    expect(reopenedService.requiresPurchaseRecovery, isTrue);

    gateway.purchaseError = null;
    gateway.inventory = [verifiedPurchase()];
    final restored = await reopenedService.restorePurchases();

    expect(restored.credited, 1);
    expect(reopenedStore.credits, 105);
    expect(reopenedStore.purchaseRecoveryRequired, isFalse);
    expect(reopenedService.requiresPurchaseRecovery, isFalse);
  });

  test('duplicate direct delivery is not credited twice', () async {
    final (store, gateway, service) = await setup();
    expect((await service.buy('credit_10')).credited, 1);
    expect((await service.buy('credit_10')).alreadyCredited, 1);
    expect(store.credits, 105);
    expect(gateway.consumes, 2);
  });

  test(
    'rejects wrong package, product, signature, token and purchase state',
    () async {
      final (store, gateway, service) = await setup();
      for (final invalid in [
        verifiedPurchase(package: 'other.app'),
        verifiedPurchase(id: 'credit_35'),
        verifiedPurchase(signature: ''),
        verifiedPurchase(token: ''),
        verifiedPurchase(purchased: false),
      ]) {
        gateway.next = invalid;
        await expectLater(
          service.buy('credit_10'),
          throwsA(isA<BillingException>()),
        );
        // Each malformed delivery leaves recovery required; reconcile the
        // empty inventory before exercising the next invalid purchase shape.
        await service.restorePurchases();
      }
      expect(store.credits, 5);
      expect(gateway.consumes, 0);
    },
  );

  test(
    'restore skips invalid/unknown products and reports no false success',
    () async {
      final (store, gateway, service) = await setup();
      gateway.inventory = [
        verifiedPurchase(id: 'unknown'),
        verifiedPurchase(package: 'other.app'),
        verifiedPurchase(signature: ''),
      ];
      final result = await service.restorePurchases();
      expect(result.skipped, 3);
      expect(result.credited, 0);
      expect(result.message, contains('مورد نامعتبر یا نامرتبط پردازش نشد'));
      expect(service.requiresPurchaseRecovery, isTrue);
      expect(store.credits, 5);
      expect(gateway.consumes, 0);
    },
  );

  test(
    'unknown catalog products do not block future purchases',
    () async {
      final (store, gateway, service) = await setup();
      await store.setPurchaseRecoveryRequired(true);
      expect(service.requiresPurchaseRecovery, isTrue);

      gateway.inventory = [verifiedPurchase(id: 'some-other-sku')];
      final result = await service.restorePurchases();
      expect(result.skipped, 1);
      expect(result.credited, 0);
      // The unrelated SKU must not keep the recovery guard engaged.
      expect(service.requiresPurchaseRecovery, isFalse);
      expect(store.purchaseRecoveryRequired, isFalse);
      // A real purchase is still allowed afterwards.
      expect((await service.buy('credit_10')).credited, 1);
    },
  );

  test(
    'known product with malformed metadata still requires restore',
    () async {
      final (store, gateway, service) = await setup();
      gateway.inventory = [verifiedPurchase(package: 'other.app')];
      final result = await service.restorePurchases();
      expect(result.skipped, 1);
      expect(service.requiresPurchaseRecovery, isTrue);
    },
  );

  test('restore credits multiple distinct valid tokens atomically', () async {
    final (store, gateway, service) = await setup();
    gateway.inventory = [
      verifiedPurchase(token: 'a'),
      verifiedPurchase(id: 'credit_35', token: 'b'),
      verifiedPurchase(token: 'a'),
    ];
    final result = await service.restorePurchases();
    expect(result.credited, 2);
    expect(result.alreadyCredited, 0);
    expect(store.credits, 370);
  });

  test(
    'cancellation and connection errors are sanitized; no credit changes',
    () async {
      final (store, gateway, service) = await setup();
      gateway.purchaseError = PlatformException(
        code: 'PURCHASE_CANCELLED',
        message: 'raw platform data',
      );
      await expectLater(
        service.buy('credit_10'),
        throwsA(
          isA<BillingException>()
              .having((e) => e.cancelled, 'cancelled', isTrue)
              .having(
                (e) => e.message,
                'safe',
                isNot(contains('raw platform')),
              ),
        ),
      );
      gateway.connectFails = true;
      await expectLater(
        service.restorePurchases(),
        throwsA(
          isA<BillingException>().having(
            (e) => e.message,
            'safe',
            isNot(contains('sensitive')),
          ),
        ),
      );
      expect(store.credits, 5);
    },
  );

  test('overlapping purchase operations are rejected', () async {
    final (store, gateway, service) = await setup();
    gateway.purchaseGate = Completer<void>();
    final first = service.buy('credit_10');
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      service.buy('credit_35'),
      throwsA(isA<BillingException>()),
    );
    gateway.purchaseGate!.complete();
    await first;
    expect(gateway.purchases, 1);
    expect(store.credits, 105);
  });

  test(
    'a stalled purchase times out, releases the shop lock and can be retried',
    () async {
      final store = await EducationStore.open();
      final gateway = FakeGateway();
      gateway.purchaseGate = Completer<void>();
      final service = BazaarBillingService(
        store,
        gateway: gateway,
        publicKey: 'test-public-key',
        catalogConfirmed: true,
        supportedPlatform: true,
        operationTimeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        service.buy('credit_10'),
        throwsA(
          isA<BillingException>().having(
            (error) => error.message,
            'safe timeout',
            contains('خریدها را بازیابی کن'),
          ),
        ),
      );
      // Future.timeout does not cancel the native purchase. Keep the
      // gateway lock until the original operation has actually settled.
      expect(service.isBusy, isTrue);
      expect(store.credits, 5);
      gateway.purchaseGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      gateway.purchaseGate = null;

      // A timed-out native purchase must be reconciled before another charge.
      await service.restorePurchases();
      expect(service.isBusy, isFalse);
      final retry = await service.buy('credit_10');
      expect(retry.credited, 1);
      expect(store.credits, 105);
      expect(gateway.purchases, 2);
    },
  );

  test(
    'loads real gateway prices without hardcoded monetary amounts',
    () async {
      final (_, _, service) = await setup();
      final products = await service.loadProducts();
      expect(products, hasLength(3));
      expect(products.map((item) => item.product.id), [
        'credit_10',
        'credit_35',
        'credit_90',
      ]);
      expect(products.map((item) => item.product.credits), [100, 265, 550]);
      expect(
        products.every((product) => product.price == 'قیمت آزمایشی بازار'),
        isTrue,
      );
    },
  );
}
