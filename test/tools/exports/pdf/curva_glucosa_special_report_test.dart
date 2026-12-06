import 'package:flutter_test/flutter_test.dart';
import 'package:serum_app_front/src/tools/exports/pdf/templates/atopica_30i_helper.dart';
import 'package:serum_app_front/src/tools/exports/pdf/templates/curva_glucosa_helper.dart';
import 'package:serum_app_front/src/tools/exports/pdf/templates/curva_glucosa_pdf_template.dart';
import 'package:serum_app_front/src/tools/exports/pdf/templates/glucosuria_pdf_template.dart';
import 'package:serum_business/serum_business.dart';

OrderInDb _makeOrder(List<OrderTestResult> results) {
  return OrderInDb(
    id: 'ord_jin07719',
    branchId: 'branch_1',
    patientId: 'pat_1',
    patientInfo: PatientInfo(
      name: 'Melissa Johanna Rodriguez',
      dateOfBirth: 631152000000,
      gender: 'female',
    ),
    doctorInfo: DoctorInfo(name: 'Kenny Villatoro'),
    results: results,
    createdAt: 1772000000000,
  );
}

BranchInDb _makeBranch() {
  return BranchInDb(
    id: 'branch_1',
    name: 'Laboratorio Clínico Inmaculada Concepción',
    address: 'Jinotega',
    phone: '2222-3333',
    createdAt: 1772000000000,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpecialReportRegistry & CurvaGlucosa / Glucosuria', () {
    test('detects Curva de Glucosa 2h 3pts and orders 3 points', () {
      final order = _makeOrder([
        OrderTestResult(
          labTestId: 't3',
          parameterName: 'Glucosa 120 Minutos',
          parentExamName: 'Curva de Glucosa 2 Horas (3 Puntos)',
          dataType: 'numeric',
          unitOfMeasure: 'mg/dL',
          resultValue: '203',
        ),
        OrderTestResult(
          labTestId: 't1',
          parameterName: 'Glucosa Basal (Ayunas)',
          parentExamName: 'Curva de Glucosa 2 Horas (3 Puntos)',
          dataType: 'numeric',
          unitOfMeasure: 'mg/dL',
          resultValue: '92',
        ),
        OrderTestResult(
          labTestId: 't2',
          parameterName: 'Glucosa 60 Minutos',
          parentExamName: 'Curva de Glucosa 2 Horas (3 Puntos)',
          dataType: 'numeric',
          unitOfMeasure: 'mg/dL',
          resultValue: '189',
        ),
      ]);

      final formats = SpecialReportRegistry.resolveAvailableFormats(order);
      expect(formats.map((f) => f.id), [
        SpecialReportFormat.curvaGlucosa2h3pts.id,
        SpecialReportFormat.standard.id,
      ]);

      final split = CurvaGlucosaHelper.splitResults(order);
      expect(split.points.map((p) => p.shortLabel).toList(), ['Ayunas', '60 Min', '120 Min']);
      expect(split.points.map((p) => p.numericValue).toList(), [92.0, 189.0, 203.0]);
      expect(split.others, isEmpty);
    });

    test('detects Glucosuria 2h 3pts and builds PDFs for both formats', () async {
      final order = _makeOrder([
        OrderTestResult(
          labTestId: 'g1',
          parameterName: 'Glucosa Basal (Ayunas)',
          parentExamName: 'Curva de Glucosa 2 Horas (3 Puntos)',
          dataType: 'numeric',
          unitOfMeasure: 'mg/dL',
          resultValue: '92',
        ),
        OrderTestResult(
          labTestId: 'u1',
          parameterName: 'Glucosuria Basal (Ayunas)',
          parentExamName: 'Glucosuria 2 Horas (3 Puntos)',
          dataType: 'qualitative',
          resultValue: 'Negativo',
        ),
        OrderTestResult(
          labTestId: 'u2',
          parameterName: 'Glucosuria 60 Minutos',
          parentExamName: 'Glucosuria 2 Horas (3 Puntos)',
          dataType: 'qualitative',
          resultValue: '+',
        ),
        OrderTestResult(
          labTestId: 'u3',
          parameterName: 'Glucosuria 120 Minutos',
          parentExamName: 'Glucosuria 2 Horas (3 Puntos)',
          dataType: 'qualitative',
          resultValue: '+++',
        ),
      ]);

      final formats = SpecialReportRegistry.resolveAvailableFormats(order);
      expect(formats.map((f) => f.id), [
        SpecialReportFormat.curvaGlucosa2h3pts.id,
        SpecialReportFormat.glucosuria2h3pts.id,
        SpecialReportFormat.standard.id,
      ]);

      final glucoSplit = Glucosuria2hHelper.splitResults(order);
      expect(glucoSplit.points[0].isNegative, isTrue);
      expect(glucoSplit.points[0].glucosuriaLevelIndex, 0);
      expect(glucoSplit.points[1].isPositive, isTrue);
      expect(glucoSplit.points[1].glucosuriaLevelIndex, 2);
      expect(glucoSplit.points[2].isPositive, isTrue);
      expect(glucoSplit.points[2].glucosuriaLevelIndex, 4);
      expect(glucoSplit.others.length, 1);

      final branch = _makeBranch();
      final pdf1 = await CurvaGlucosaPdfTemplate(order: order, branch: branch).buildDocument();
      final bytes1 = await pdf1.save();
      expect(bytes1, isNotEmpty);

      final pdf2 = await GlucosuriaPdfTemplate(order: order, branch: branch).buildDocument();
      final bytes2 = await pdf2.save();
      expect(bytes2, isNotEmpty);

      final titular = BioanalystInfo(name: 'Lic. Titular', title: 'DIRECTOR', code: 'C-1');
      final auxiliar = BioanalystInfo(name: 'Lic. Auxiliar', title: 'AUXILIAR', code: 'C-2');
      final pdf1Double = await CurvaGlucosaPdfTemplate(
        order: order,
        branch: branch,
        signer: titular,
        secondarySigner: auxiliar,
      ).buildDocument();
      expect(await pdf1Double.save(), isNotEmpty);

      final pdf2Double = await GlucosuriaPdfTemplate(
        order: order,
        branch: branch,
        signer: titular,
        secondarySigner: auxiliar,
      ).buildDocument();
      expect(await pdf2Double.save(), isNotEmpty);
    });
  });
}
