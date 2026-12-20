"""Convert the trained Keras brain-tumor classifier to TFLite.

The Flutter app runs the model fully on-device with `flutter_litert`, so the
Keras `.keras` archive from the original project is converted to a `.tflite`
flatbuffer bundled under `assets/models/`.

Usage (from the Flutter project root):

    python tools/convert_model.py \
        --keras ../cancer_cells-master/z_monolithic/brain_tumor_classifier.keras \
        --out assets/models/brain_tumor_classifier.tflite \
        --test-dir ../cancer_cells-master/z_model_training_/test_images

Requirements: tensorflow (2.16+), pillow, numpy.
"""

from __future__ import annotations

import argparse
import pathlib
import sys

import numpy as np

INPUT_SIZE = (128, 128)
CLASS_LABELS = {0: "No Tumor", 1: "Tumor Present"}


def preprocess(image_bytes: bytes) -> np.ndarray:
    """Mirror the Dart preprocessing: RGB, 128x128, /255, NHWC batch."""
    from io import BytesIO

    from PIL import Image

    image = Image.open(BytesIO(image_bytes)).convert("RGB").resize(INPUT_SIZE)
    array = np.asarray(image, dtype=np.float32) / 255.0
    return np.expand_dims(array, axis=0)


def _strip_unknown_keys(config) -> bool:
    """Remove config keys added by newer Keras versions (e.g. quantization_config)."""
    changed = False
    if isinstance(config, dict):
        if 'quantization_config' in config and config['quantization_config'] is None:
            del config['quantization_config']
            changed = True
        for value in config.values():
            changed = _strip_unknown_keys(value) or changed
    elif isinstance(config, list):
        for value in config:
            changed = _strip_unknown_keys(value) or changed
    return changed


def _sanitize_keras_archive(path: pathlib.Path) -> pathlib.Path | None:
    """Write a temp copy of the .keras archive with unknown config keys removed."""
    import json
    import tempfile
    import zipfile

    try:
        with zipfile.ZipFile(path) as src:
            config = json.loads(src.read('config.json'))
            if not _strip_unknown_keys(config):
                return None
            tmp = pathlib.Path(tempfile.mkdtemp()) / 'model_sanitized.keras'
            with zipfile.ZipFile(tmp, 'w', zipfile.ZIP_DEFLATED) as dst:
                for item in src.infolist():
                    data = src.read(item.filename)
                    if item.filename == 'config.json':
                        data = json.dumps(config).encode('utf-8')
                    dst.writestr(item, data)
            return tmp
    except Exception:
        return None


def load_keras_model(path: pathlib.Path):
    import tensorflow as tf

    try:
        return tf.keras.models.load_model(path, compile=False)
    except Exception as first_error:
        sanitized = _sanitize_keras_archive(path)
        if sanitized is None:
            raise
        print(
            f"Config needed sanitising ({first_error.__class__.__name__}); "
            "loading patched copy"
        )
        return tf.keras.models.load_model(sanitized, compile=False)


def convert(keras_path: pathlib.Path, out_path: pathlib.Path) -> None:
    import tensorflow as tf

    model = load_keras_model(keras_path)
    input_shape = model.input_shape
    print(f"Loaded Keras model: {keras_path}")
    print(f"  input shape : {input_shape}")
    print(f"  output shape: {model.output_shape}")

    if tuple(input_shape[1:]) != (INPUT_SIZE[0], INPUT_SIZE[1], 3):
        raise SystemExit(
            f"Unexpected model input shape {input_shape}; expected (None, 128, 128, 3)"
        )

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    # Keep float32 weights/activations so on-device outputs match Keras.
    converter.optimizations = []
    tflite_bytes = converter.convert()

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(tflite_bytes)
    print(f"Wrote {out_path} ({len(tflite_bytes) / 1024 / 1024:.2f} MB)")

    interpreter = tf.lite.Interpreter(model_path=str(out_path))
    interpreter.allocate_tensors()
    print("  TFLite inputs :", interpreter.get_input_details()[0]["shape"])
    print("  TFLite outputs:", interpreter.get_output_details()[0]["shape"])


def verify(
    keras_path: pathlib.Path, tflite_path: pathlib.Path, test_dir: pathlib.Path
) -> None:
    """Compare Keras and TFLite predictions on the labelled test images."""
    import tensorflow as tf

    keras_model = load_keras_model(keras_path)
    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    input_index = interpreter.get_input_details()[0]["index"]
    output_index = interpreter.get_output_details()[0]["index"]

    samples: list[tuple[pathlib.Path, int]] = []
    for label, folder in ((0, "no"), (1, "yes")):
        for path in sorted((test_dir / folder).glob("*")):
            if path.suffix.lower() in {".jpg", ".jpeg", ".png", ".bmp", ".tif", ".tiff"}:
                samples.append((path, label))

    if not samples:
        print(f"No test images found under {test_dir}")
        return

    max_abs_diff = 0.0
    keras_correct = 0
    tflite_correct = 0
    mismatches = 0
    for path, true_label in samples:
        batch = preprocess(path.read_bytes())
        keras_prob = float(keras_model.predict(batch, verbose=0)[0][0])

        interpreter.set_tensor(input_index, batch)
        interpreter.invoke()
        tflite_prob = float(interpreter.get_tensor(output_index)[0][0])

        diff = abs(keras_prob - tflite_prob)
        max_abs_diff = max(max_abs_diff, diff)
        if (keras_prob > 0.5) == (true_label == 1):
            keras_correct += 1
        if (tflite_prob > 0.5) == (true_label == 1):
            tflite_correct += 1
        if (keras_prob > 0.5) != (tflite_prob > 0.5):
            mismatches += 1
            print(
                f"  MISMATCH {path.name}: keras={keras_prob:.4f} tflite={tflite_prob:.4f} "
                f"(true={CLASS_LABELS[true_label]})"
            )

    total = len(samples)
    print(f"Verified on {total} test images:")
    print(f"  max |keras - tflite| probability diff : {max_abs_diff:.6f}")
    print(f"  class mismatches                      : {mismatches}")
    print(f"  keras accuracy                        : {keras_correct}/{total} ({keras_correct / total:.1%})")
    print(f"  tflite accuracy                       : {tflite_correct}/{total} ({tflite_correct / total:.1%})")
    if max_abs_diff > 1e-4:
        print("WARNING: TFLite and Keras outputs differ by more than 1e-4", file=sys.stderr)
        sys.exit(1)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keras", required=True, type=pathlib.Path)
    parser.add_argument("--out", required=True, type=pathlib.Path)
    parser.add_argument("--test-dir", type=pathlib.Path, default=None)
    args = parser.parse_args()

    convert(args.keras, args.out)
    if args.test_dir is not None:
        verify(args.keras, args.out, args.test_dir)


if __name__ == "__main__":
    main()
