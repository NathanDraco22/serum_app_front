import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serum_app_front/src/cubits/app_session_cubit/app_session_cubit.dart';
import 'package:serum_app_front/src/cubits/imports_cubit/imports_cubit.dart';
import 'package:serum_app_front/src/cubits/imports_cubit/imports_state.dart';
import 'package:serum_app_front/src/modules/imports/view/imports_screen.dart';
import 'package:serum_app_front/src/modules/imports/widgets/reference_values_migration_card.dart';
import 'package:serum_business/serum_business.dart';

class _FakeBranchesRepository extends Fake implements BranchesRepository {
  @override
  Future<List<BranchInDb>> getAllBranches({
    bool showDeleted = false,
    bool forceRefresh = false,
  }) async =>
      [];
}

class _MockAppSessionCubit extends Cubit<AppSessionState>
    implements AppSessionCubit {
  _MockAppSessionCubit()
    : super(
        AppSessionState(
          status: AppSessionStatus.authenticated,
          currentUser: UserInDb(
            id: 'admin-1',
            username: 'admin',
            name: 'Administrador',
            role: 'admin',
            accessLevel: 5,
            branches: const ['ORIGIN_BRANCH'],
            createdAt: 1000,
          ),
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImportsDataSource implements ImportsDataSource {
  @override
  Future<Map<String, dynamic>> migrateReferenceValues({
    required List<Map<String, dynamic>> tests,
  }) async =>
      {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImportsRepository extends ImportsRepository {
  List<Map<String, dynamic>>? migratedTests;

  _FakeImportsRepository() : super(_FakeImportsDataSource());

  @override
  Future<ReferenceValuesMigrationResult> migrateReferenceValues({
    required List<Map<String, dynamic>> tests,
  }) async {
    migratedTests = tests;
    return const ReferenceValuesMigrationResult(
      success: false,
      message:
          'Migración completada con incidencias: 1 actualizadas, 1 no encontradas, 0 omitidas.',
      totalProcessed: 2,
      updatedCount: 1,
      notFoundCodes: ['NO-EXISTE'],
      skippedCodes: [],
    );
  }
}

void main() {
  Widget buildCardWidget(
    ImportsCubit cubit, {
    ReferenceValuesFilePicker? onPickFile,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BlocProvider.value(
            value: cubit,
            child: ReferenceValuesMigrationCard(
              isLoading: false,
              onPickFile: onPickFile,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renderiza estado inicial con botón migrar deshabilitado', (
    tester,
  ) async {
    final repo = _FakeImportsRepository();
    final cubit = ImportsCubit(importsRepository: repo);

    await tester.pumpWidget(buildCardWidget(cubit));

    expect(
      find.text('Migrar Valores de Referencia (Archivo JSON)'),
      findsOneWidget,
    );
    expect(find.text('Seleccionar archivo .json'), findsOneWidget);

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Migrar Valores de Referencia'),
    );
    expect(button.onPressed, isNull);
    await cubit.close();
  });

  testWidgets('muestra error si el JSON no tiene estructura válida', (
    tester,
  ) async {
    final repo = _FakeImportsRepository();
    final cubit = ImportsCubit(importsRepository: repo);
    final invalidBytes = Uint8List.fromList(
      utf8.encode(jsonEncode({'tests': []})),
    );

    await tester.pumpWidget(
      buildCardWidget(
        cubit,
        onPickFile: () async => (name: 'empty.json', bytes: invalidBytes),
      ),
    );

    await tester.tap(find.text('Seleccionar archivo .json'));
    await tester.pumpAndSettle();

    expect(
      find.text('La lista de pruebas a migrar no puede estar vacía.'),
      findsOneWidget,
    );
    await cubit.close();
  });

  testWidgets(
    'previsualiza reference_values_migration.json y ejecuta migración al confirmar',
    (tester) async {
      final repo = _FakeImportsRepository();
      final cubit = ImportsCubit(importsRepository: repo);

      final jsonBytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'tests': [
              {
                'code': 'AC-URIC',
                'referenceValues': [
                  {
                    'patientType': 'general',
                    'gender': 'male',
                    'minValue': 3.5,
                    'maxValue': 7.2,
                    'useGender': true,
                  },
                  {
                    'patientType': 'general',
                    'gender': 'female',
                    'minValue': 2.6,
                    'maxValue': 6.0,
                    'useGender': true,
                  },
                ],
              },
              {
                'code': 'NO-EXISTE',
                'referenceValues': [
                  {'patientType': 'general', 'minValue': 1, 'maxValue': 2},
                ],
              },
            ],
          }),
        ),
      );

      await tester.pumpWidget(
        buildCardWidget(
          cubit,
          onPickFile: () async =>
              (name: 'reference_values_migration.json', bytes: jsonBytes),
        ),
      );

      await tester.tap(find.text('Seleccionar archivo .json'));
      await tester.pumpAndSettle();

      expect(find.text('reference_values_migration.json'), findsOneWidget);
      expect(find.text('2 pruebas'), findsOneWidget);
      expect(find.text('3 rangos'), findsOneWidget);

      await tester.tap(find.text('Migrar Valores de Referencia'));
      await tester.pumpAndSettle();

      expect(find.text('Confirmar Migración de Rangos'), findsOneWidget);
      await tester.tap(find.text('Migrar Rangos'));
      await tester.pumpAndSettle();

      expect(repo.migratedTests, hasLength(2));
      expect(repo.migratedTests!.first['code'], 'AC-URIC');
      expect(cubit.state, isA<ImportsReferenceValuesSuccess>());

      await cubit.close();
    },
  );

  testWidgets(
    'ImportsScreen muestra tarjeta de resultados al completar migración',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      final repo = _FakeImportsRepository();
      final branchesRepo = _FakeBranchesRepository();
      final cubit = ImportsCubit(importsRepository: repo);

      await tester.pumpWidget(
        MaterialApp(
          home: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<BranchesRepository>.value(value: branchesRepo),
              RepositoryProvider<ImportsRepository>.value(value: repo),
            ],
            child: MultiBlocProvider(
              providers: [
                BlocProvider<AppSessionCubit>(
                  create: (_) => _MockAppSessionCubit(),
                ),
              ],
              child: ImportsScreen(cubit: cubit),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await cubit.migrateReferenceValues(
        tests: [
          {
            'code': 'AC-URIC',
            'referenceValues': [
              {'minValue': 2.6, 'maxValue': 6.0},
            ],
          },
        ],
        fileName: 'reference_values_migration.json',
      );
      await tester.pumpAndSettle();

      expect(find.text('Resultado de Migración de Rangos'), findsOneWidget);
      expect(
        find.text('Códigos no encontrados (1): NO-EXISTE'),
        findsOneWidget,
      );

      await cubit.close();
    },
  );
}
