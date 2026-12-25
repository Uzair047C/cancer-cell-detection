import 'image_processor.dart';

/// Offline, rule-based assistant that powers the in-app chat.
///
/// The app has no cloud AI dependency — prediction runs on-device — so the
/// assistant answers common questions about the classifier, MRI scans and the
/// app's features from a built-in knowledge base.
class LocalAssistant {
  LocalAssistant._();

  static const String welcome =
      "Hello! I'm medAI Assistant, an offline guide built into this app. I "
      "can explain how the on-device brain-tumor classifier works, what the "
      "classification and confidence mean, what the processed images show, "
      "and what to do next.";

  static const List<String> suggestedPrompts = [
    'What does "Tumor Present" mean?',
    'How does the detection model work?',
    'What do the processed images show?',
    'What should I do after a scan?',
  ];

  static String reply(String question, {String? scanContext}) {
    final q = question.toLowerCase().trim();
    if (q.isEmpty) {
      return "Ask me anything about the scan classification, the model, the "
          'processed images, or what to do next.';
    }

    // Greetings / thanks.
    if (RegExp(r'\b(hi|hello|hey|salam|assalam|good (morning|afternoon|evening))\b')
        .hasMatch(q)) {
      return "Hello! I'm medAI Assistant — your offline guide for this app. "
          'You can ask me about the scan classification, how the model works, '
          'the processed images, or what to do next.';
    }
    if (RegExp(r'\b(thanks|thank you|thx)\b').hasMatch(q)) {
      return "You're welcome! Remember that automated results are a screening "
          'aid, not a medical diagnosis — always discuss them with a '
          'qualified clinician.';
    }

    // Comparison between tumor and no-tumor results.
    if (RegExp(
            r'\b(difference|compare|comparison|versus|vs)\b.*'
            r'\b(tumou?r|positive)\b.*'
            r'\b(no tumou?r|non.?tumou?r|negative|normal)\b')
        .hasMatch(q)) {
      return _difference;
    }

    // Questions about the current scan / report.
    if (RegExp(
            r'\b(my scan|this scan|my result|my report|the result|the report|'
            r'explain (my|the|this) (scan|result|report)|what does my)\b')
        .hasMatch(q)) {
      return _explainScan(scanContext);
    }

    // Specific classification terms.
    if (RegExp(r'\btumou?r present\b|\bpositive\b|\bfinding\b').hasMatch(q) &&
        !RegExp(r'\bno tumou?r\b|\bnegative\b').hasMatch(q)) {
      return _explainTumorPresent(scanContext);
    }
    if (RegExp(r'\bno tumou?r\b|\bnegative\b|\bnormal scan\b').hasMatch(q)) {
      return _explainNoTumor(scanContext);
    }

    // How the model works / accuracy / confidence.
    if (RegExp(
            r'\b(how (does|do) (it|this|the model|the app|the classifier)|'
            r'how it works|model|algorithm|cnn|neural|prediction|accuracy|'
            r'accurate|confidence)\b')
        .hasMatch(q)) {
      return _howItWorks;
    }

    // Processed image variants.
    if (RegExp(
            r'\b(processed|variant|clahe|heatmap|canny|edge|morpholog|contour|'
            r'gallery|render)\b')
        .hasMatch(q)) {
      return _processedImages;
    }

    // What to do next.
    if (RegExp(
            r'\b(next|what should i do|should i do|doctor|clinician|'
            r'treatment|cure|consult|advice|follow.?up)\b')
        .hasMatch(q)) {
      return _nextSteps;
    }

    // Symptoms.
    if (RegExp(r'\b(symptom|signs?)\b').hasMatch(q)) {
      return 'Brain tumor symptoms vary and are often caused by other '
          'conditions. Common ones include new or persistent headaches, '
          'seizures, vision or hearing changes, nausea or vomiting, balance '
          'problems, confusion or personality changes, and weakness on one '
          'side. This app cannot diagnose symptoms — please see a doctor if '
          'you are concerned.';
    }

    // Privacy / data handling.
    if (RegExp(
            r'\b(privacy|private|data|upload|internet|offline|store|storage|'
            r'secure|where.*(image|photo|scan))\b')
        .hasMatch(q)) {
      return 'Privacy: your image is analyzed entirely on this device using '
          'the bundled model, so it never leaves the phone. Saved reports '
          '(the image copy and result) are stored locally in the app and are '
          'visible only to your account on this device. Signing in uses '
          'Firebase Authentication; no scan images are uploaded to Firebase.';
    }

    // Reports / PDF.
    if (RegExp(r'\b(pdf|print|export|history|save a report|download)\b')
        .hasMatch(q)) {
      return 'Every completed scan is saved to the Reports tab with its '
          'original image and result. Open a report to view the processed '
          'views, print or save it as a PDF, or delete it. Reports are stored '
          'locally on this device for the signed-in user.';
    }

    // General MRI / brain tumor questions.
    if (RegExp(r'\b(mri|magnetic|what is a brain tumou?r|brain tumou?r)\b')
        .hasMatch(q)) {
      return 'A brain MRI uses magnetic fields and radio waves to create '
          'detailed images of the brain. In this app, the image is classified '
          'by an on-device CNN trained on brain MRI scans labeled "tumor" / '
          '"no tumor". The model looks for patterns in the image and does not '
          'explain its reasoning, which is why a clinician should always '
          'review the scan.';
    }

    // Identity.
    if (RegExp(r'\b(who are you|what are you|your name|about you)\b')
        .hasMatch(q)) {
      return "I'm medAI Assistant, an offline guide built into this app. I "
          'answer common questions about the classifier, MRI scans and the '
          "app's features using a built-in knowledge base — I don't use an "
          'internet connection.';
    }

    return 'I\'m an offline guide, so I can help with a limited set of '
        'topics. Try asking:\n'
        '• What does "Tumor Present" mean?\n'
        '• How does the detection model work?\n'
        '• What do the processed images show?\n'
        '• What should I do after a scan?\n'
        '• Is my data private?';
  }

  static String _explainScan(String? scanContext) {
    if (scanContext == null || scanContext.trim().isEmpty) {
      return "You don't have an active scan in this chat yet. Run a scan from "
          "the Scan tab, then tap 'Ask medAI about this scan' on the result "
          'to bring the context here.';
    }
    final isFinding = scanContext.contains('Tumor Present');
    if (isFinding) {
      return 'Here is your scan summary: $scanContext\n\n'
          'The classifier flagged a possible tumor (probability above 50%). '
          'Treat this as a prompt for clinical review, not a diagnosis. A '
          'radiologist or clinician should review the original image and '
          'decide whether further imaging or tests are needed.\n\n'
          '$_difference';
    }
    return 'Here is your scan summary: $scanContext\n\n'
        'The classifier did not detect a tumor (probability 50% or below). '
        'That is reassuring, though it is not a guarantee. If you have '
        'symptoms, share the scan with a clinician.\n\n'
        '$_difference';
  }

  static String _explainTumorPresent(String? scanContext) {
    final base = '"Tumor Present" means the on-device CNN classifier '
        'estimated a tumor probability above 50% for the uploaded scan. It is '
        'a screening signal, not a diagnosis: the model can produce false '
        'positives and negatives. Share the report and original scan with a '
        'radiologist or clinician for proper evaluation.';
    if (scanContext != null && scanContext.contains('Tumor Present')) {
      return 'Your current scan: $scanContext\n\n$base';
    }
    return base;
  }

  static String _explainNoTumor(String? scanContext) {
    final base = '"No Tumor" means the classifier estimated a tumor '
        'probability of 50% or less. That is reassuring, but it is not a '
        'guarantee — if you have symptoms, follow up with a clinician.';
    if (scanContext != null && scanContext.contains('No Tumor')) {
      return 'Your current scan: $scanContext\n\n$base';
    }
    return base;
  }

  static const String _difference =
      '"Tumor Present" vs "No Tumor":\n'
      '• Tumor Present — the on-device CNN estimated a tumor probability above '
      '50% and flagged abnormal tissue density. It is a screening signal, not '
      'a diagnosis.\n'
      '• No Tumor — the model estimated a probability of 50% or less and did '
      'not detect a significant abnormality.\n'
      'In both cases the result is a screening aid; a clinician should review '
      'the image and decide on further tests.';

  static const String _howItWorks =
      'The app runs a convolutional neural network fully on-device (no '
      'internet needed):\n'
      '• Input: 128 × 128 RGB image, pixel values scaled to 0–1\n'
      '• 4 convolution + max-pooling blocks (16 → 32 → 64 → 128 filters)\n'
      '• Dense layer (256 units) → sigmoid output\n'
      '• Probability > 0.5 → "Tumor Present", otherwise "No Tumor"\n'
      'It is the same brain-tumor classifier trained in the original project, '
      'converted to TensorFlow Lite (LiteRT). "Confidence" is the probability '
      'of the predicted class; the detailed findings also show the raw tumor '
      'probability.';

  static String get _processedImages {
    final b = StringBuffer(
      'After each scan the app generates six processed views on-device:\n',
    );
    for (final key in variantOrder) {
      b.writeln('• ${variantLabels[key]} — ${variantDescriptions[key]}');
    }
    b.write(
      'Tap any image in the gallery to view it full size. These are for '
      'visual reference only; the classifier uses the original RGB image.',
    );
    return b.toString();
  }

  static const String _nextSteps =
      'After a scan:\n'
      '1. Review the classification, confidence and detailed findings.\n'
      '2. Open Reports to keep or delete the saved report, and use '
      '"Print / Save PDF" for a shareable copy.\n'
      '3. Share the original image and report with a qualified clinician or '
      'radiologist — automated output is not a medical diagnosis.\n'
      'If you notice symptoms such as persistent headaches, seizures, vision '
      'changes or weakness, seek medical advice promptly.';
}
