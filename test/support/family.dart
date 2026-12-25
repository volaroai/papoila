import 'package:night_test/setup/model.dart';
import 'package:night_test/setup/sample_services.dart';

/// The sample phones, with whatever the nursery phone is to have answered.
class AnsweringDesk extends SampleSetupServices {
  AnsweringDesk(this.answer, {super.now});

  final NurseryAnswer answer;

  @override
  bool get isSample => false;

  @override
  Stream<FamilyNews> watchPhones() => super.watchPhones().map(
    (news) => FamilyNews(
      // Alone, a phone only knows about itself and the nursery.
      answer == NurseryAnswer.given
          ? news.phones
          : [
              const FamilyPhone(
                id: 'this',
                name: 'Sam’s phone',
                role: PhoneRole.parent,
                isThisPhone: true,
              ),
              FamilyPhone(
                id: 'nursery',
                name: 'Old iPhone',
                role: PhoneRole.nursery,
                lastUsed: DateTime(2026, 12, 23, 7),
              ),
            ],
      answer,
      outside: answer == NurseryAnswer.given ? news.outside : null,
    ),
  );
}
