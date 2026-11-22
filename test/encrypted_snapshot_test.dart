import 'package:flutter_test/flutter_test.dart';

import 'package:ledger_in_hand/core/encrypted_snapshot.dart';

void main() {
  const plaintext = '{"format":"ledger-in-hand-sync","amount":12.34}';

  test('encrypted snapshot round trips and hides plaintext', () async {
    final encrypted = await EncryptedSnapshotCodec.encrypt(
      plaintext,
      password: 'correct horse battery staple',
      deviceId: 'device-1',
    );

    expect(EncryptedSnapshotCodec.isEncrypted(encrypted), isTrue);
    expect(encrypted, isNot(contains('"amount":12.34')));
    expect(encrypted, isNot(contains('12.34')));

    final restored = await EncryptedSnapshotCodec.decrypt(
      encrypted,
      password: 'correct horse battery staple',
    );
    expect(restored, plaintext);
  });

  test('updatedAt is readable without decryption', () async {
    final updatedAt = DateTime.utc(2026, 11, 21, 13, 45, 30);
    final encrypted = await EncryptedSnapshotCodec.encrypt(
      plaintext,
      password: 'pass',
      deviceId: 'device-1',
      updatedAt: updatedAt,
    );

    expect(EncryptedSnapshotCodec.updatedAt(encrypted), updatedAt);
  });

  test('wrong passphrase fails decryption', () async {
    final encrypted = await EncryptedSnapshotCodec.encrypt(
      plaintext,
      password: 'pass',
      deviceId: 'device-1',
    );

    await expectLater(
      EncryptedSnapshotCodec.decrypt(encrypted, password: 'wrong'),
      throwsA(
        isA<EncryptedSnapshotException>().having(
          (error) => error.code,
          'code',
          'invalid_encryption_password',
        ),
      ),
    );
  });

  test('empty passphrase is rejected', () async {
    await expectLater(
      EncryptedSnapshotCodec.encrypt(
        plaintext,
        password: '   ',
        deviceId: 'device-1',
      ),
      throwsA(
        isA<EncryptedSnapshotException>().having(
          (error) => error.code,
          'code',
          'missing_encryption_password',
        ),
      ),
    );
  });

  test('plaintext snapshots remain compatible', () {
    expect(EncryptedSnapshotCodec.isEncrypted(plaintext), isFalse);
    expect(EncryptedSnapshotCodec.updatedAt(plaintext), isNull);
  });
}
