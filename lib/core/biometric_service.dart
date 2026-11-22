import 'package:local_auth/local_auth.dart';

class BiometricService {
  static const _probeTimeout = Duration(seconds: 3);
  static const _authTimeout = Duration(seconds: 90);

  final LocalAuthentication auth;

  BiometricService({LocalAuthentication? auth})
    : auth = auth ?? LocalAuthentication();

  Future<bool> isSupported() async {
    try {
      return await auth.isDeviceSupported().timeout(_probeTimeout);
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasBiometrics() async {
    try {
      return await auth.canCheckBiometrics.timeout(_probeTimeout);
    } catch (_) {
      return false;
    }
  }

  Future<bool> unlock(String reason) async {
    try {
      return await auth
          .authenticate(
            localizedReason: reason,
            options: const AuthenticationOptions(
              biometricOnly: false,
              stickyAuth: true,
              useErrorDialogs: true,
            ),
          )
          .timeout(_authTimeout);
    } catch (_) {
      return false;
    }
  }
}
