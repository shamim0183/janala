/// Pure Dart domain entities for Voluntary bKash Supporter & Theme Previews.
library;

class SupporterViewState {
  const SupporterViewState({
    this.isSupporter = false,
    this.themeId = 'red',
    this.previewSecondsLeft = 0,
    this.bkashNumber = '',
    this.hasQr = false,
    this.hasPendingRequest = false,
    this.busy = false,
  });

  final bool isSupporter;
  final String themeId;
  final int previewSecondsLeft;
  final String bkashNumber;
  final bool hasQr;
  final bool hasPendingRequest;
  final bool busy;

  bool get isPreviewing => previewSecondsLeft > 0;

  SupporterViewState copyWith({
    bool? isSupporter,
    String? themeId,
    int? previewSecondsLeft,
    String? bkashNumber,
    bool? hasQr,
    bool? hasPendingRequest,
    bool? busy,
  }) =>
      SupporterViewState(
        isSupporter: isSupporter ?? this.isSupporter,
        themeId: themeId ?? this.themeId,
        previewSecondsLeft: previewSecondsLeft ?? this.previewSecondsLeft,
        bkashNumber: bkashNumber ?? this.bkashNumber,
        hasQr: hasQr ?? this.hasQr,
        hasPendingRequest: hasPendingRequest ?? this.hasPendingRequest,
        busy: busy ?? this.busy,
      );
}

class SupportSubmitOutcome {
  const SupportSubmitOutcome({required this.ok, required this.message});
  final bool ok;
  final String message;
}
