import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

enum GeoPermissionOutcome {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  unavailable,
}

class GeoCoordinates {
  final double latitude;
  final double longitude;

  const GeoCoordinates({
    required this.latitude,
    required this.longitude,
  });
}

class GeoLocationException implements Exception {
  final GeoPermissionOutcome outcome;
  final String message;

  const GeoLocationException({
    required this.outcome,
    required this.message,
  });

  @override
  String toString() => message;
}

abstract class GeolocationService {
  Future<GeoCoordinates> requestAndGetCurrentPosition();
}

class GeolocatorService implements GeolocationService {
  const GeolocatorService();

  @override
  Future<GeoCoordinates> requestAndGetCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const GeoLocationException(
          outcome: GeoPermissionOutcome.serviceDisabled,
          message:
              'Serviço de localização desativado. Ative o GPS do dispositivo ou realize o check-in por QR Code.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw const GeoLocationException(
          outcome: GeoPermissionOutcome.denied,
          message:
              'Permissão de localização recusada. Você pode conceder acesso depois ou usar o check-in por QR Code.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        throw const GeoLocationException(
          outcome: GeoPermissionOutcome.deniedForever,
          message:
              'A permissão de localização foi negada permanentemente. Ajuste nas configurações do sistema ou utilize o check-in por QR Code.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return GeoCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on GeoLocationException {
      rethrow;
    } on TimeoutException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Tempo esgotado ao obter o sinal de GPS. Tente novamente em área aberta ou utilize o check-in por QR Code.',
      );
    } on LocationServiceDisabledException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.serviceDisabled,
        message:
            'Serviço de localização desativado. Ative o GPS do dispositivo ou realize o check-in por QR Code.',
      );
    } on PermissionDeniedException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.denied,
        message:
            'Permissão de localização recusada pelo navegador ou sistema. Utilize o check-in por QR Code.',
      );
    } on PermissionRequestInProgressException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Já existe uma solicitação de permissão de localização em andamento. Aguarde e tente novamente.',
      );
    } on MissingPluginException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Geolocalização não disponível neste dispositivo. Utilize o check-in por QR Code.',
      );
    } on UnimplementedError {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Geolocalização não suportada nesta plataforma. Utilize o check-in por QR Code.',
      );
    } on PlatformException {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Não foi possível acessar o serviço de localização do dispositivo. Utilize o check-in por QR Code.',
      );
    } catch (_) {
      throw const GeoLocationException(
        outcome: GeoPermissionOutcome.unavailable,
        message:
            'Não foi possível obter sua localização agora. Tente novamente ou utilize o check-in por QR Code.',
      );
    }
  }
}

final geolocationServiceProvider = Provider<GeolocationService>(
  (ref) => const GeolocatorService(),
);
