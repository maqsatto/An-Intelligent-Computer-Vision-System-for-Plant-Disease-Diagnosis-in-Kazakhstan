import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../../catalog/domain/crop.dart';

class TflitePrediction {
  const TflitePrediction(this.classId, this.probability);

  final String classId;
  final double probability;
}

/// Runs one bundled per-crop model. Class order comes from `assets/data/crops.json`.
class TfliteClassifier {
  const TfliteClassifier();

  static const int inputSize = 224;

  Future<List<TflitePrediction>> classify({required Uint8List bytes, required Crop crop}) async {
    final ByteData asset;
    try {
      asset = await rootBundle.load('assets/models/${crop.id}.tflite');
    } on Exception {
      throw ModelMissing(crop.id);
    }

    final interpreter = Interpreter.fromBuffer(
      asset.buffer.asUint8List(),
      options: InterpreterOptions()..threads = 2,
    );
    try {
      final pixels = await _preprocess(bytes);
      final input = [
        List.generate(
          inputSize,
          (y) => List.generate(inputSize, (x) {
            final offset = (y * inputSize + x) * 3;
            return [pixels[offset], pixels[offset + 1], pixels[offset + 2]];
          }),
        ),
      ];
      final output = [List<double>.filled(crop.classes.length, 0)];
      interpreter.run(input, output);

      final probabilities = output.first;
      final order = List<int>.generate(probabilities.length, (i) => i)
        ..sort((a, b) => probabilities[b].compareTo(probabilities[a]));
      return [
        for (final index in order.take(3))
          TflitePrediction(crop.classes[index].classId, probabilities[index].clamp(0.0, 1.0)),
      ];
    } finally {
      interpreter.close();
    }
  }

  static Future<Float32List> _preprocess(Uint8List bytes) =>
      Isolate.run(() => _preprocessSync(bytes, inputSize));

  static Float32List _preprocessSync(Uint8List bytes, int size) {
    var image = img.decodeImage(bytes);
    if (image == null) throw const FormatException('Не удалось прочитать изображение');
    image = img.bakeOrientation(image);
    final side = math.min(image.width, image.height);
    image = img.copyCrop(
      image,
      x: (image.width - side) ~/ 2,
      y: (image.height - side) ~/ 2,
      width: side,
      height: side,
    );
    image = img.copyResize(image, width: size, height: size, interpolation: img.Interpolation.average);
    final result = Float32List(size * size * 3);
    var offset = 0;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final pixel = image.getPixel(x, y);
        result[offset++] = pixel.r.toDouble();
        result[offset++] = pixel.g.toDouble();
        result[offset++] = pixel.b.toDouble();
      }
    }
    return result;
  }
}

class ModelMissing implements Exception {
  const ModelMissing(this.cropId);

  final String cropId;
}
