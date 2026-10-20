import 'package:flutter/widgets.dart';
import 'package:welcometothedisco/services/firebase_service.dart';

/// Tells the voter when their auto-saved vote isn't being stored.
///
/// Votes save silently a moment after each pick, which is right when it works.
/// But nothing is stored until 2 head-to-head rounds are decided, and a failed
/// save used to vanish into the log, so a voter could leave believing they'd
/// voted. This speaks up once when the 2-round minimum applies, once per run
/// of failures, and confirms when saving recovers.
mixin PollSaveFeedback<T extends StatefulWidget> on State<T> {
  bool _toldAboutMinRounds = false;
  bool _saveFailing = false;

  /// Shows a short message (each screen uses its own snackbar style).
  void showVoteMessage(String message);

  void reportPollSave(PollSaveResult result) {
    if (!mounted) return;
    switch (result) {
      case PollSaveResult.tooFewRounds:
        if (_toldAboutMinRounds) return;
        _toldAboutMinRounds = true;
        showVoteMessage('Your vote saves once you have picked 2 rounds.');
      case PollSaveResult.failed:
        if (_saveFailing) return;
        _saveFailing = true;
        showVoteMessage("Couldn't save your vote. It will retry on your next pick.");
      case PollSaveResult.saved:
        if (!_saveFailing) return;
        _saveFailing = false;
        showVoteMessage('Vote saved.');
    }
  }
}
