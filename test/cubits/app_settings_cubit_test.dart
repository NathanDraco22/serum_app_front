import 'package:flutter_test/flutter_test.dart';
import 'package:serum_app_front/src/cubits/app_settings/app_settings_cubit.dart';
import 'package:serum_app_front/src/cubits/app_settings/app_settings_state.dart';
import 'package:serum_business/serum_business.dart';

class _FakeAppSettingsRepository extends AppSettingsRepository {
  _FakeAppSettingsRepository() : super(AppSettingsDataSource());

  AppSettingModel? _settings;
  Object? getError;
  Object? updateError;

  set seedSettings(AppSettingModel? value) => _settings = value;

  @override
  AppSettingModel? get currentAppSettings => _settings;

  @override
  Future<AppSettingModel> getCurrentAppSettings() async {
    if (getError != null) throw getError!;
    _settings ??= AppSettingModel(
      id: 'Default',
      currency: AppCurrency.nio,
      createdAt: 1,
    );
    return _settings!;
  }

  @override
  Future<AppSettingModel> updateAppSettings(
    String appSettingId,
    UpdateAppSetting body,
  ) async {
    if (updateError != null) throw updateError!;
    final current = _settings ?? await getCurrentAppSettings();
    final updated = current.copyWith(
      useCost: body.useCost,
      usePrice2: body.usePrice2,
      allowEditPrice: body.allowEditPrice,
      currency: body.currency,
    );
    _settings = updated;
    return updated;
  }

  @override
  void clearCache() {
    _settings = null;
  }
}

void main() {
  late AppSettingsCubit cubit;

  setUp(() {
    cubit = AppSettingsCubit(_FakeAppSettingsRepository());
  });

  tearDown(() async {
    NumberFormatter.configureCurrencyResolver(null);
    await cubit.close();
  });

  test('expone NIO como fallback antes de cargar la configuración', () {
    expect(cubit.currency, AppCurrency.nio);
    expect(NumberFormatter.currency, AppCurrency.nio);
    expect(NumberFormatter.convertToMoneyLike(15050), 'C\$150.50');
  });

  test('el resolver usa la moneda cargada y se actualiza sin setters', () async {
    final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;

    await cubit.loadSettings();
    expect(cubit.currency, AppCurrency.nio);
    expect(NumberFormatter.convertToMoneyLike(15050), 'C\$150.50');

    await repo.updateAppSettings(
      'Default',
      const UpdateAppSetting(currency: AppCurrency.usd),
    );
    await cubit.loadSettings();

    expect(cubit.currency, AppCurrency.usd);
    expect(NumberFormatter.convertToMoneyLike(15050), 'US\$150.50');
  });

  test('updateSettings emite la nueva moneda y el formatter la refleja', () async {
    await cubit.loadSettings();

    final success = await cubit.updateSettings(
      const UpdateAppSetting(currency: AppCurrency.eur),
    );

    expect(success, isTrue);
    expect(cubit.currency, AppCurrency.eur);
    expect(NumberFormatter.convertToMoneyLike(15050), '€150.50');
  });

  test('reset limpia la configuración y vuelve al fallback', () async {
    await cubit.loadSettings();
    await cubit.updateSettings(
      const UpdateAppSetting(currency: AppCurrency.usd),
    );
    expect(NumberFormatter.currency, AppCurrency.usd);

    cubit.reset();

    expect(cubit.currency, AppCurrency.nio);
    expect(NumberFormatter.currency, AppCurrency.nio);
  });

  group('AppSettingsCubit - ApiError y ErrorMessageMixin', () {
    test('loadSettings emite AppSettingsError con código conocido', () async {
      final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;
      repo.getError = UnauthorizedException({});

      await cubit.loadSettings();

      expect(cubit.state, isA<AppSettingsError>());
      final errorState = cubit.state as AppSettingsError;
      expect(errorState.error.code, 'UNAUTHORIZED');
      expect(errorState.message, defaultErrorMessages['UNAUTHORIZED']);
    });

    test('loadSettings usa reason del backend para código desconocido',
        () async {
      final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;
      repo.getError = BadRequestException(
        {
          'code': 'SETTINGS_UNAVAILABLE',
          'reason': 'Configuración temporalmente bloqueada.',
        },
        400,
      );

      await cubit.loadSettings();

      expect(cubit.state, isA<AppSettingsError>());
      final errorState = cubit.state as AppSettingsError;
      expect(errorState.error.code, 'SETTINGS_UNAVAILABLE');
      expect(errorState.message, 'Configuración temporalmente bloqueada.');
    });

    test('updateSettings emite APP_SETTINGS_NOT_LOADED cuando no hay configuración',
        () async {
      final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;
      repo.getError = ServerException({});

      final ok = await cubit.updateSettings(
        const UpdateAppSetting(useCost: true),
      );

      expect(ok, isFalse);
      expect(cubit.state, isA<AppSettingsError>());
      final errorState = cubit.state as AppSettingsError;
      expect(errorState.error.code, 'APP_SETTINGS_NOT_LOADED');
      expect(errorState.message, 'No hay configuración activa cargada');
    });

    test('updateSettings preserva lastSettings y mapea error conocido',
        () async {
      final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;
      await cubit.loadSettings();
      repo.updateError = ForbiddenException({});

      final ok = await cubit.updateSettings(
        const UpdateAppSetting(usePrice2: true),
      );

      expect(ok, isFalse);
      expect(cubit.state, isA<AppSettingsError>());
      final errorState = cubit.state as AppSettingsError;
      expect(errorState.error.code, 'FORBIDDEN');
      expect(errorState.message, defaultErrorMessages['FORBIDDEN']);
      expect(errorState.lastSettings, isNotNull);
      expect(errorState.lastSettings!.id, 'Default');
    });
  });

  group('AppSettingsCubit - policy', () {
    test('expone valores por defecto cuando no hay configuración cargada', () {
      final policy = cubit.policy;

      expect(policy.currency, AppCurrency.nio);
      expect(policy.useCost, isFalse);
      expect(policy.usePrice2, isFalse);
      expect(policy.allowEditPrice, isFalse);
      expect(policy.maxPriceLevel, 1);
      expect(policy.activePriceLevels, [1]);
      expect(policy.canViewCost, isFalse);
    });

    test('refleja valores reales tras loadSettings y updateSettings', () async {
      final repo = cubit.appSettingsRepository as _FakeAppSettingsRepository;
      repo.seedSettings = AppSettingModel(
        id: 'tenant-1',
        useCost: true,
        usePrice2: true,
        allowEditPrice: true,
        currency: AppCurrency.usd,
        createdAt: 100,
      );

      await cubit.loadSettings();

      expect(cubit.policy.currency, AppCurrency.usd);
      expect(cubit.policy.useCost, isTrue);
      expect(cubit.policy.usePrice2, isTrue);
      expect(cubit.policy.allowEditPrice, isTrue);
      expect(cubit.policy.maxPriceLevel, 2);
      expect(cubit.policy.activePriceLevels, [1, 2]);
      expect(cubit.policy.canViewCost, isTrue);

      final updated = await cubit.updateSettings(
        const UpdateAppSetting(
          usePrice2: false,
          currency: AppCurrency.eur,
        ),
      );

      expect(updated, isTrue);
      expect(cubit.policy.currency, AppCurrency.eur);
      expect(cubit.policy.useCost, isTrue);
      expect(cubit.policy.usePrice2, isFalse);
      expect(cubit.policy.allowEditPrice, isTrue);
      expect(cubit.policy.maxPriceLevel, 1);
      expect(cubit.policy.activePriceLevels, [1]);
      expect(cubit.policy.canViewCost, isTrue);
    });
  });
}
