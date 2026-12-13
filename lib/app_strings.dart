import 'package:flutter/widgets.dart';

import 'app_controller.dart';

class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  static AppStrings of(BuildContext context) {
    return AppStrings(AppScope.of(context).language);
  }

  String get appName => 'Smart Student AI';

  String get heroBadge => _pick(en: '', fr: '', ar: '');

  String get heroTitle => 'Smart Student AI';

  String get heroSubtitle => _pick(
    en: 'Your intelligent companion for academic success.',
    fr: 'Votre compagnon intelligent pour le succès académique.',
    ar: 'رفيقك الذكي للنجاح الأكاديمي.',
  );

  String get metricModules => _pick(
    en: '3 learning modules',
    fr: '3 modules d apprentissage',
    ar: '3 وحدات تعلم',
  );

  String get metricThemes =>
      _pick(en: '3 themes', fr: '3 thèmes', ar: '3 سمات');

  String get metricLanguages =>
      _pick(en: '3 app languages', fr: '3 langues', ar: '3 لغات');

  String get customizeWorkspaceTitle => _pick(
    en: 'Shape the workspace',
    fr: 'Personnalise l espace',
    ar: 'خصص مساحة التعلم',
  );

  String get customizeWorkspaceSubtitle => _pick(
    en: 'Switch theme, brightness and language instantly. Your choices stay saved for the next launch.',
    fr: 'Change le theme, la luminosite et la langue instantanement. Les choix restent enregistres.',
    ar: 'بدّل السمة والسطوع واللغة. يتم حفظ اختياراتك.',
  );

  String get themeSectionTitle =>
      _pick(en: 'Themes', fr: 'Themes', ar: 'السمات');

  String get brightnessSectionTitle =>
      _pick(en: 'Brightness', fr: 'Luminosite', ar: 'السطوع');

  String get brightnessLightLabel =>
      _pick(en: 'Light', fr: 'Clair', ar: 'فاتح');

  String get brightnessDarkLabel => _pick(en: 'Dark', fr: 'Sombre', ar: 'داكن');

  String get languageSectionTitle =>
      _pick(en: 'Languages', fr: 'Langues', ar: 'اللغات');

  String get settingsTooltip => _pick(
    en: 'Theme, brightness and language',
    fr: 'Theme, luminosite et langue',
    ar: 'السمة والسطوع واللغة',
  );

  String get accountLabel => _pick(en: 'Account', fr: 'Compte', ar: 'الحساب');

  String get accountGuest => _pick(
    en: 'Anonymous user',
    fr: 'Utilisateur anonyme',
    ar: 'مستخدم مجهول',
  );

  String get logoutLabel =>
      _pick(en: 'Logout', fr: 'Se deconnecter', ar: 'تسجيل الخروج');

  String get launchModuleTitle =>
      _pick(en: 'Launch a module', fr: 'Lance un module', ar: 'افتح وحدة');

  String get launchModuleSubtitle => _pick(
    en: 'Each module is tuned for a different part of the Primary 7 study cycle.',
    fr: 'Chaque module cible une etape differente du travail en 7e primaire.',
    ar: 'كل وحدة مهيأة لجزء مختلف من دورة الدراسة في الصف السابع.',
  );

  String get progressTitle =>
      _pick(en: 'Level and XP', fr: 'Niveau et XP', ar: 'المستوى وXP');

  String get progressSubtitle => _pick(
    en: 'Dictation sessions and practice tests now build saved progress automatically.',
    fr: 'Les seances de dictee et les tests pratiques alimentent maintenant une progression sauvegardee automatiquement.',
    ar: 'جلسات الإملاء والاختبارات العملية تبني الآن تقدماً محفوظاً تلقائياً.',
  );

  String progressLevelLabel(int level) =>
      _pick(en: 'Level $level', fr: 'Niveau $level', ar: 'المستوى $level');

  String progressXpLabel(int xp) =>
      _pick(en: '$xp XP total', fr: '$xp XP au total', ar: '$xp XP إجمالي');

  String progressNextLevelLabel(int current, int target) => _pick(
    en: 'Next level: $current / $target XP',
    fr: 'Niveau suivant : $current / $target XP',
    ar: 'المستوى التالي: $current / $target XP',
  );

  String get progressQuestionsLabel => _pick(
    en: 'Questions saved',
    fr: 'Questions sauvegardees',
    ar: 'الأسئلة المحفوظة',
  );

  String get progressDictationsLabel => _pick(
    en: 'Dictations saved',
    fr: 'Dictees sauvegardees',
    ar: 'الإملاءات المحفوظة',
  );

  String get progressUnavailable => _pick(
    en: 'Saved progress is unavailable on this device right now.',
    fr: 'La progression sauvegardee est indisponible sur cet appareil pour le moment.',
    ar: 'التقدم المحفوظ غير متاح على هذا الجهاز حالياً.',
  );

  String get progressLoading => _pick(
    en: 'Loading progress...',
    fr: 'Chargement de la progression...',
    ar: 'جاري تحميل التقدم...',
  );

  String progressXpSavedMessage(int xp, int level) => _pick(
    en: '+$xp XP saved. Level $level.',
    fr: '+$xp XP sauvegardes. Niveau $level.',
    ar: '+$xp XP تم حفظها. المستوى $level.',
  );

  String progressLevelUpMessage(int xp, int level) => _pick(
    en: '+$xp XP. Level up to $level.',
    fr: '+$xp XP. Passage au niveau $level.',
    ar: '+$xp XP. وصلت إلى المستوى $level.',
  );

  String get progressSaveFailed => _pick(
    en: 'Progress could not be saved right now.',
    fr: 'La progression n a pas pu etre sauvegardee pour le moment.',
    ar: 'تعذر حفظ التقدم الآن.',
  );

  String get plannerTitle => _pick(
    en: 'Study Planner',
    fr: 'Planificateur d etude',
    ar: 'مخطط الدراسة',
  );

  String get plannerSubtitle => _pick(
    en: 'Capture homework, set deadlines, and keep the week under control.',
    fr: 'Ajoute les devoirs, fixe des dates limites et garde la semaine maitrisee.',
    ar: 'سجل الواجبات، وحدد المواعيد، وسيطر على اسبوعك الدراسي.',
  );

  String get plannerBadge => _pick(
    en: 'Persistent tasks',
    fr: 'Taches sauvegardees',
    ar: 'مهام محفوظة',
  );

  String get dictationTitle => _pick(
    en: 'Dictation Lab',
    fr: 'Laboratoire de dictee',
    ar: 'مختبر الاملاء',
  );

  String get dictationSubtitle => _pick(
    en: 'Scan a passage, record the learner, and inspect accuracy word by word.',
    fr: 'Scanne un texte, enregistre l eleve et verifie la precision mot par mot.',
    ar: 'امسح النص، وسجل التلميذ، ثم راجع الدقة كلمة بكلمة.',
  );

  String get dictationBadge =>
      _pick(en: 'OCR + speech', fr: 'OCR + voix', ar: 'OCR + صوت');

  String get dictationImportTitle => _pick(
    en: 'Use Hub Text?',
    fr: 'Utiliser le texte du Hub ?',
    ar: 'استخدام نص المركز؟',
  );

  String get dictationImportMessage => _pick(
    en: 'Do you want to use the text currently in your Learning Hub, or start with a new input?',
    fr: 'Voulez-vous utiliser le texte actuel du Hub d\'apprentissage ou commencer avec une nouvelle saisie ?',
    ar: 'هل تريد استخدام النص الموجود حالياً في مركز التعلم، أم البدء بمدخلات جديدة؟',
  );

  String get dictationImportNew =>
      _pick(en: 'New Input', fr: 'Nouvelle saisie', ar: 'مدخلات جديدة');

  String get dictationImportHub => _pick(
    en: 'Use Hub Text',
    fr: 'Utiliser le texte du Hub',
    ar: 'استخدام نص المركز',
  );

  String get dictationFileNotFound => _pick(
    en: 'Selected file not found',
    fr: 'Fichier sélectionné introuvable',
    ar: 'الملف المحدد غير موجود',
  );

  String get dictationProcessingCancelled => _pick(
    en: 'Processing cancelled',
    fr: 'Traitement annulé',
    ar: 'تم إلغاء المعالجة',
  );

  String get dictationCancel => _pick(en: 'Cancel', fr: 'Annuler', ar: 'إلغاء');

  String get dictationImagePickerFailed => _pick(
    en: 'Failed to pick image',
    fr: 'Échec de la sélection d\'image',
    ar: 'فشل في اختيار الصورة',
  );

  String get dictationFilePickerFailed => _pick(
    en: 'Failed to pick file',
    fr: 'Échec de la sélection de fichier',
    ar: 'فشل في اختيار الملف',
  );

  String themeName(AppThemeOption option) {
    return switch (option) {
      AppThemeOption.ocean => _pick(en: 'Ocean', fr: 'Océan', ar: 'بحر'),
      AppThemeOption.sunrise => _pick(en: 'Sunrise', fr: 'Aube', ar: 'فجر'),
      AppThemeOption.forest => _pick(en: 'Forest', fr: 'Forêt', ar: 'غابة'),
      AppThemeOption.custom => _pick(
        en: 'Custom',
        fr: 'Personnalisé',
        ar: 'مخصص',
      ),
    };
  }

  String get customColorSectionTitle => _pick(
    en: 'Custom color',
    fr: 'Couleur personnalisée',
    ar: 'اللون المخصص',
  );

  String get customColorPickerHint => _pick(
    en: 'Tap a color to apply, or use the slider to explore.',
    fr: 'Appuie sur une couleur pour l\'appliquer ou utilise la barre.',
    ar: 'اضغط على لون لتطبيقه أو استخدم شريط التمرير.',
  );

  String get settingsResetData => _pick(
    en: 'Reset all data',
    fr: 'Réinitialiser les données',
    ar: 'إعادة تعيين البيانات',
  );

  String get settingsResetDataConfirmTitle =>
      _pick(en: 'Clear everything?', fr: 'Tout effacer ?', ar: 'مسح الكل؟');

  String get settingsResetDataConfirmMessage => _pick(
    en: 'This will delete all stored progress and tasks. This action cannot be undone.',
    fr: 'Cela supprimera toutes les progressions et tâches enregistrées. Cette action est irréversible.',
    ar: 'سيؤدي هذا إلى حذف كل التقدّم والمهام المخزنة. لا يمكن التراجع عن هذا الإجراء.',
  );

  String get settingsResetDataConfirmAction =>
      _pick(en: 'Reset', fr: 'Réinitialiser', ar: 'إعادة');

  String languageName(AppLanguage option) {
    return switch (option) {
      AppLanguage.english => _pick(
        en: 'English',
        fr: 'Anglais',
        ar: 'الانجليزية',
      ),
      AppLanguage.french => _pick(en: 'French', fr: 'Francais', ar: 'الفرنسية'),
      AppLanguage.arabic => _pick(en: 'Arabic', fr: 'Arabe', ar: 'العربية'),
    };
  }

  String get plannerClearCompletedTooltip => _pick(
    en: 'Clear completed',
    fr: 'Supprimer les terminees',
    ar: 'حذف المهام المكتملة',
  );

  String get plannerCaptureTitle => _pick(
    en: 'Capture the next task',
    fr: 'Ajoute la prochaine tache',
    ar: 'اضف المهمة التالية',
  );

  String get plannerCaptureSubtitle => _pick(
    en: 'Add a task, set its priority, and attach a due date when needed.',
    fr: 'Ajoute une tache, choisis sa priorite et fixe une date si besoin.',
    ar: 'اضف مهمة وحدد اولويتها وتاريخها عند الحاجة.',
  );

  String get plannerTaskTitleLabel =>
      _pick(en: 'Task title', fr: 'Titre de la tache', ar: 'عنوان المهمة');

  String get plannerTaskTitleHint => _pick(
    en: 'Finish algebra worksheet',
    fr: 'Finir la fiche d algebre',
    ar: 'انهاء ورقة الجبر',
  );

  String get plannerPriorityLabel =>
      _pick(en: 'Priority', fr: 'Priorite', ar: 'الاولوية');

  String get plannerNoDueDate =>
      _pick(en: 'No due date', fr: 'Pas de date', ar: 'بدون تاريخ');

  String get plannerNoTime =>
      _pick(en: 'No time', fr: 'Pas d\'heure', ar: 'بدون توقيت');

  String get plannerAddTask =>
      _pick(en: 'Add task', fr: 'Ajouter', ar: 'اضف المهمة');

  String get plannerSaving =>
      _pick(en: 'Saving...', fr: 'Enregistrement...', ar: 'جارٍ الحفظ...');

  String get plannerOpen => _pick(en: 'Open', fr: 'Ouvertes', ar: 'مفتوحة');

  String get plannerDone => _pick(en: 'Done', fr: 'Terminees', ar: 'منجزة');

  String get plannerDueSoon =>
      _pick(en: 'Due soon', fr: 'Bientot dues', ar: 'قريبة');

  String get plannerTaskBoard =>
      _pick(en: 'Task board', fr: 'Tableau des taches', ar: 'لوحة المهام');

  String get plannerTaskBoardSubtitle => _pick(
    en: 'Pull to refresh after external changes.',
    fr: 'Tire pour actualiser apres des changements externes.',
    ar: 'اسحب للتحديث بعد اي تغييرات خارجية.',
  );

  String get plannerEmptyTitle => _pick(
    en: 'Your planner is clear.',
    fr: 'Le planning est vide.',
    ar: 'مخططك فارغ.',
  );

  String get plannerEmptySubtitle => _pick(
    en: 'Add the first task above to start structuring the week.',
    fr: 'Ajoute la premiere tache ci-dessus pour organiser la semaine.',
    ar: 'اضف اول مهمة في الاعلى لبدء تنظيم الاسبوع.',
  );

  String get plannerDeleteTaskTooltip =>
      _pick(en: 'Delete task', fr: 'Supprimer la tache', ar: 'حذف المهمة');

  String get plannerErrorTitle => _pick(
    en: 'Planner unavailable',
    fr: 'Planning indisponible',
    ar: 'المخطط غير متاح',
  );

  String plannerErrorMessage(String details) => _pick(
    en: 'The planner storage could not start. $details',
    fr: 'Le stockage du planning n a pas pu demarrer. $details',
    ar: 'تعذر تشغيل تخزين المخطط. $details',
  );

  String get retryAction =>
      _pick(en: 'Retry', fr: 'Reessayer', ar: 'اعادة المحاولة');

  String plannerTaskAddedMessage() => _pick(
    en: 'Task added to your planner.',
    fr: 'La tache a ete ajoutee au planning.',
    ar: 'تمت اضافة المهمة الى المخطط.',
  );

  String plannerTaskRemovedMessage(String taskTitle) => _pick(
    en: 'Removed "$taskTitle" from the planner.',
    fr: '"$taskTitle" a ete retire du planning.',
    ar: 'تم حذف "$taskTitle" من المخطط.',
  );

  String plannerClearedCompletedMessage(int count) => _pick(
    en: 'Cleared $count completed task(s).',
    fr: '$count tache(s) terminee(s) supprimee(s).',
    ar: 'تم حذف $count مهمة مكتملة.',
  );

  String plannerDeadlineLabel(String date) =>
      _pick(en: 'Due $date', fr: 'Pour $date', ar: 'الاستحقاق $date');

  String plannerAddedLabel(String date) =>
      _pick(en: 'Added $date', fr: 'Ajoutee $date', ar: 'اضيفت $date');

  String get plannerNoDeadline =>
      _pick(en: 'No deadline', fr: 'Sans date limite', ar: 'بدون موعد');

  String priorityLabel(String priority) {
    return switch (priority) {
      'High' => _pick(en: 'High', fr: 'Haute', ar: 'عالية'),
      'Low' => _pick(en: 'Low', fr: 'Faible', ar: 'منخفضة'),
      _ => _pick(en: 'Medium', fr: 'Moyenne', ar: 'متوسطة'),
    };
  }

  String get dictationResetTooltip =>
      _pick(en: 'Reset', fr: 'Reinitialiser', ar: 'اعادة');

  String get dictationFeedbackOn => _pick(
    en: 'Sound and vibration alerts are on',
    fr: 'Alertes sonores et vibrations activees',
    ar: 'تنبيهات الصوت والاهتزاز مفعلة',
  );

  String get dictationFeedbackOff => _pick(
    en: 'Sound and vibration alerts are off',
    fr: 'Alertes sonores et vibrations desactivees',
    ar: 'تنبيهات الصوت والاهتزاز معطلة',
  );

  String get dictationCardTitle => _pick(
    en: 'Capture and assess dictation',
    fr: 'Capturer et evaluer la dictee',
    ar: 'التقاط الاملاء وتقييمه',
  );

  String get dictationInitialStatus => _pick(
    en: 'Import a printed passage first, then record the learner reading it aloud.',
    fr: 'Importe d abord un texte imprime, puis enregistre la lecture de l eleve.',
    ar: 'حمّل نصاً مطبوعاً اولاً، ثم سجل قراءة التلميذ بصوت مرتفع.',
  );

  String get dictationReadingImage => _pick(
    en: 'Reading text from the selected image...',
    fr: 'Lecture du texte depuis l image selectionnee...',
    ar: 'جار قراءة النص من الصورة المختارة...',
  );

  String get dictationReadingFile => _pick(
    en: 'Loading text from the selected file...',
    fr: 'Chargement du texte depuis le fichier selectionne...',
    ar: 'جار تحميل النص من الملف المحدد...',
  );

  String get dictationNoTextDetected => _pick(
    en: 'No readable text was detected. Try a clearer image.',
    fr: 'Aucun texte lisible n a ete detecte. Essaie une image plus nette.',
    ar: 'لم يتم العثور على نص واضح. جرّب صورة اوضح.',
  );

  String get dictationPassageLoaded => _pick(
    en: 'Passage loaded. You can now record the learner.',
    fr: 'Texte charge. Tu peux maintenant enregistrer l eleve.',
    ar: 'تم تحميل النص. يمكنك الان تسجيل التلميذ.',
  );

  String get dictationChoosingPassage => _pick(
    en: 'AI is reading the detected text and choosing the best passage to dictate...',
    fr: 'L IA lit le texte detecte et choisit le meilleur passage a dicter...',
    ar: 'يقرأ الذكاء الاصطناعي النص المكتشف ويختار افضل مقطع للاملاء...',
  );

  String get dictationPreviewTitle => _pick(
    en: 'AI picked your passage',
    fr: 'L IA a choisi ton passage',
    ar: 'اختار الذكاء الاصطناعي المقطع',
  );

  String get dictationPreviewSubtitle => _pick(
    en: 'Review the passage below. Proceed to dictate it, or edit it first.',
    fr: 'Lis le passage ci-dessous. Continue pour le dicter, ou modifie-le d abord.',
    ar: 'راجع المقطع ادناه. تابع لاملائه او عدّله اولاً.',
  );

  String get dictationChosenByAi => _pick(
    en: 'Chosen by AI from the detected text',
    fr: 'Choisi par l IA depuis le texte detecte',
    ar: 'اختاره الذكاء الاصطناعي من النص المكتشف',
  );

  String get dictationChosenFromText => _pick(
    en: 'Selected from the detected text',
    fr: 'Selectionne depuis le texte detecte',
    ar: 'مختار من النص المكتشف',
  );

  String get dictationProceed =>
      _pick(en: 'Proceed', fr: 'Continuer', ar: 'متابعة');

  String get dictationEdit => _pick(en: 'Edit', fr: 'Modifier', ar: 'تعديل');

  String get dictationPreviewCancelled => _pick(
    en: 'Import cancelled. Nothing was loaded.',
    fr: 'Import annule. Rien n a ete charge.',
    ar: 'تم الغاء الاستيراد. لم يتم تحميل شيء.',
  );

  String get dictationCharacters =>
      _pick(en: 'characters', fr: 'caracteres', ar: 'حرفاً');

  String get dictationRecognitionFailed => _pick(
    en: 'Text recognition failed. Try again with a sharper, well-lit image.',
    fr: 'La reconnaissance du texte a echoue. Essaie avec une image plus nette.',
    ar: 'فشل التعرف على النص. حاول بصورة اوضح واضاءة افضل.',
  );

  String get dictationUnsupportedFile => _pick(
    en: 'This file type is not supported yet. Use an image or a plain text file.',
    fr: 'Ce type de fichier n est pas encore pris en charge. Utilise une image ou un fichier texte.',
    ar: 'هذا النوع من الملفات غير مدعوم حاليا. استخدم صورة أو ملفا نصيا عاديا.',
  );

  String get dictationOcrSupportNote => _pick(
    en: 'Photos go through our OCR service, which automatically picks the best free recognition engine for the image. Clear, high-contrast photos work best; if nothing is detected you can type or load a text file instead.',
    fr: 'Les photos passent par notre service OCR, qui choisit automatiquement le meilleur moteur de reconnaissance gratuit. Les images nettes et contrastées fonctionnent mieux ; si rien n est détecté, tu peux saisir ou charger un fichier texte.',
    ar: 'تمر الصور عبر خدمة OCR التي تختار تلقائياً أفضل محرك تعرف مجاني للصورة. تعمل الصور الواضحة وعالية التباين بشكل أفضل؛ وإذا لم يتم اكتشاف نص يمكنك الكتابة أو تحميل ملف نصي.',
  );

  String get dictationLoadBeforeRecording => _pick(
    en: 'Load a passage before recording.',
    fr: 'Charge un texte avant d enregistrer.',
    ar: 'حمّل نصاً قبل التسجيل.',
  );

  String get dictationListening => _pick(
    en: 'Listening for up to 60 seconds (will stop after 2s silence)...',
    fr: 'Écoute (jusqu\'à 60s, s\'arrêtera après 2s de silence)...',
    ar: 'جارٍ الاستماع حتى 60 ثانية (يتوقف بعد ثانيتين صمت)...',
  );

  String get dictationNoSpeech => _pick(
    en: 'No speech was captured. Try again in a quieter environment.',
    fr: 'Aucune voix capturee. Reessaie dans un endroit plus calme.',
    ar: 'لم يتم التقاط صوت. حاول مجدداً في مكان اكثر هدوءاً.',
  );

  String get dictationAnalysisReady => _pick(
    en: 'Analysis ready. Review the summary below.',
    fr: 'Analyse prete. Consulte le resume ci-dessous.',
    ar: 'التحليل جاهز. راجع الملخص في الاسفل.',
  );

  String get dictationSpeechFailed => _pick(
    en: 'Speech capture failed. Check microphone permissions and retry.',
    fr: 'La capture vocale a echoue. Verifie le micro puis reessaie.',
    ar: 'فشل تسجيل الصوت. تحقق من صلاحيات الميكروفون ثم حاول مجدداً.',
  );

  String get dictationCamera =>
      _pick(en: 'Use camera', fr: 'Camera', ar: 'استخدم الكاميرا');

  String get cameraUnavailable => _pick(
    en: 'No camera is available on this device.',
    fr: 'Aucune camera n est disponible sur cet appareil.',
    ar: 'لا توجد كاميرا متوفرة على هذا الجهاز.',
  );

  String get cameraTakePhoto =>
      _pick(en: 'Take photo', fr: 'Prendre la photo', ar: 'التقط الصورة');

  String get cameraCaptureFailed => _pick(
    en: 'Could not take the photo. Try again.',
    fr: 'Impossible de prendre la photo. Reessaie.',
    ar: 'تعذر التقاط الصورة. حاول مجدداً.',
  );

  String get dictationGallery =>
      _pick(en: 'Use gallery', fr: 'Galerie', ar: 'استخدم المعرض');

  String get dictationFile =>
      _pick(en: 'Use file', fr: 'Fichier', ar: 'استخدم ملفا');

  String get dictationManualEntry =>
      _pick(en: 'Type text', fr: 'Saisir', ar: 'اكتب النص');

  String get dictationManualEntryTitle => _pick(
    en: 'Type or paste the passage',
    fr: 'Saisis ou colle le texte',
    ar: 'اكتب النص أو الصقه',
  );

  String get dictationManualEntryHint => _pick(
    en: 'Paste the expected passage here',
    fr: 'Colle ici le texte attendu',
    ar: 'الصق النص المتوقع هنا',
  );

  String get dictationManualEntryAction =>
      _pick(en: 'Load text', fr: 'Charger le texte', ar: 'حمّل النص');

  String get dictationSourcesTitle => _pick(
    en: 'Photos and sources',
    fr: 'Photos et sources',
    ar: 'الصور والمصادر',
  );

  String get dictationSourcesInHub => _pick(
    en: 'Add text or photos in the Learning Hub, then start dictation.',
    fr: 'Ajoute du texte ou des photos dans le Hub d apprentissage, puis lance la dictee.',
    ar: 'أضف نصاً أو صوراً في مركز التعلم ثم ابدأ الإملاء.',
  );

  String get dictationNoSources => _pick(
    en: 'No photos yet. Add one or more photos to extract their text.',
    fr: 'Aucune photo. Ajoute une ou plusieurs photos pour extraire leur texte.',
    ar: 'لا توجد صور بعد. أضف صورة أو أكثر لاستخراج نصها.',
  );

  String get dictationPhotoLabel => _pick(en: 'Photo', fr: 'Photo', ar: 'صورة');

  String get dictationFileLabel => _pick(en: 'File', fr: 'Fichier', ar: 'ملف');

  String get dictationManualLabel =>
      _pick(en: 'Typed text', fr: 'Texte saisi', ar: 'نص مكتوب');

  String get dictationDeleteSource =>
      _pick(en: 'Delete', fr: 'Supprimer', ar: 'حذف');

  String get dictationEditSource =>
      _pick(en: 'Edit text', fr: 'Modifier le texte', ar: 'تعديل النص');

  String get dictationCleaningText => _pick(
    en: 'Reading the text...',
    fr: 'Lecture du texte...',
    ar: 'جارٍ قراءة النص...',
  );

  String get dictationSourceDeleted =>
      _pick(en: 'Source deleted', fr: 'Source supprimee', ar: 'تم حذف المصدر');

  String get dictationUndo => _pick(en: 'Undo', fr: 'Annuler', ar: 'تراجع');

  String get dictationRecord =>
      _pick(en: 'Record', fr: 'Enregistrer', ar: 'سجل');

  String get dictationRecording =>
      _pick(en: 'Recording...', fr: 'Enregistrement...', ar: 'جار التسجيل...');

  String get dictationStopRecording =>
      _pick(en: 'Stop', fr: 'Arrêter', ar: 'إيقاف');

  String get plannerCustomReminder =>
      _pick(en: 'Custom...', fr: 'Personnalis\u00e9...', ar: 'مخصص...');

  String get plannerCustomReminderPrompt => _pick(
    en: 'Enter minutes before due date',
    fr: 'Entrez les minutes avant l\'\u00e9ch\u00e9ance',
    ar: 'أدخل الدقائق قبل الموعد',
  );

  String get plannerMinutesLabel =>
      _pick(en: 'minutes', fr: 'minutes', ar: 'دقيقة');

  String get plannerHoursLabel => _pick(en: 'hours', fr: 'heures', ar: 'ساعات');

  String get plannerDaysLabel => _pick(en: 'days', fr: 'jours', ar: 'أيام');

  String get dictationExpectedPassage =>
      _pick(en: 'Expected passage', fr: 'Texte attendu', ar: 'النص المتوقع');

  String get plannerReminderLabel =>
      _pick(en: 'Remind me', fr: 'Rappelle-moi', ar: 'ذكرني');

  String reminderIntervalLabel(int? minutes) {
    if (minutes == null) {
      return _pick(en: 'None', fr: 'Aucun', ar: 'لا يوجد');
    }
    if (minutes == 60) {
      return _pick(en: '1 hour before', fr: '1 heure avant', ar: 'قبل ساعة');
    }
    if (minutes == 120) {
      return _pick(
        en: '2 hours before',
        fr: '2 heures avant',
        ar: 'قبل ساعتين',
      );
    }
    if (minutes == 180) {
      return _pick(
        en: '3 hours before',
        fr: '3 heures avant',
        ar: 'قبل 3 ساعات',
      );
    }
    if (minutes == 240) {
      return _pick(
        en: '4 hours before',
        fr: '4 heures avant',
        ar: 'قبل 4 ساعات',
      );
    }
    if (minutes == 480) {
      return _pick(
        en: '8 hours before',
        fr: '8 heures avant',
        ar: 'قبل 8 ساعات',
      );
    }
    if (minutes == 1440) {
      return _pick(en: '1 day before', fr: '1 jour avant', ar: 'قبل يوم');
    }
    if (minutes == 2880) {
      return _pick(en: '2 days before', fr: '2 jours avant', ar: 'قبل يومين');
    }
    if (minutes == 4320) {
      return _pick(en: '3 days before', fr: '3 jours avant', ar: 'قبل 3 أيام');
    }
    return '$minutes min';
  }

  String get dictationCapturedSpeech =>
      _pick(en: 'Captured speech', fr: 'Parole capturee', ar: 'الكلام الملتقط');

  String get dictationEmptyPassage => _pick(
    en: 'No passage loaded yet.',
    fr: 'Aucun texte charge pour le moment.',
    ar: 'لم يتم تحميل نص بعد.',
  );

  String get dictationEmptySpeech => _pick(
    en: 'No learner speech recorded yet.',
    fr: 'Aucune lecture eleve enregistree pour le moment.',
    ar: 'لم يتم تسجيل قراءة التلميذ بعد.',
  );

  String get dictationPerformanceSummary => _pick(
    en: 'Performance summary',
    fr: 'Resume de performance',
    ar: 'ملخص الاداء',
  );

  String get dictationAccuracy =>
      _pick(en: 'Accuracy', fr: 'Precision', ar: 'الدقة');

  String get dictationMatched =>
      _pick(en: 'Matched', fr: 'Corrects', ar: 'مطابقة');

  String get dictationMissed =>
      _pick(en: 'Missed', fr: 'Manques', ar: 'مفقودة');

  String get dictationExtra => _pick(en: 'Extra', fr: 'Ajoutes', ar: 'زائدة');

  String get dictationLegendCorrect =>
      _pick(en: 'Correct', fr: 'Corrects', ar: 'صحيحة');

  String get dictationLegendChanged =>
      _pick(en: 'Changed', fr: 'Modifies', ar: 'متغيرة');

  String get dictationLegendMissed =>
      _pick(en: 'Missed', fr: 'Manques', ar: 'ناقصة');

  String get dictationLegendExtra =>
      _pick(en: 'Extra', fr: 'Ajoutes', ar: 'زائدة');

  String get dictationLiveFeedback =>
      _pick(en: 'Live feedback', fr: 'Retour en direct', ar: 'تقييم مباشر');

  String get dictationReadingNow =>
      _pick(en: 'Reading...', fr: 'Lecture en cours...', ar: 'جارٍ القراءة');

  String get dictationChangedWords =>
      _pick(en: 'Changed words', fr: 'Mots modifies', ar: 'كلمات متغيرة');

  String get dictationMissedWords =>
      _pick(en: 'Missed words', fr: 'Mots oublies', ar: 'كلمات ناقصة');

  String get dictationExtraWords =>
      _pick(en: 'Extra words', fr: 'Mots en plus', ar: 'كلمات زائدة');

  String get dictationResult =>
      _pick(en: 'Result', fr: 'Resultat', ar: 'النتيجة');

  String get dictationPerfectMatch => _pick(
    en: 'Strong read-through. The spoken passage matches cleanly.',
    fr: 'Lecture solide. Le texte lu correspond clairement au texte attendu.',
    ar: 'قراءة قوية. النص المنطوق يطابق النص المتوقع بشكل واضح.',
  );

  String get hubTypeYourText =>
      _pick(en: 'Input Your Text', fr: 'Entrez votre texte', ar: 'أدخل نصك');

  String get hubLearningHubBadge =>
      _pick(en: 'LEARNING HUB', fr: 'HUB D\'APPRENTISSAGE', ar: 'مركز التعلم');

  String get hubScanImageButton =>
      _pick(en: 'Scan Image', fr: 'Scanner l\'image', ar: 'مسح صورة');

  String get hubUploadFileButton =>
      _pick(en: 'Upload File', fr: 'Télécharger le fichier', ar: 'تحميل ملف');

  String get hubTypeTextButton =>
      _pick(en: 'Type Text', fr: 'Saisir le texte', ar: 'كتابة نص');

  String get hubEnterHint => _pick(
    en: 'Enter or paste your text here...',
    fr: 'Entrez ou collez votre texte ici...',
    ar: 'أدخل أو الصق نصك هنا...',
  );

  String get hubSpeakTextButton =>
      _pick(en: 'Speak Text', fr: 'Parler le texte', ar: 'التحدث بنص');

  String get hubSpeakingStatus => _pick(
    en: 'Listening... Speak your notes clearly.',
    fr: 'Ecoute... Enonce tes notes clairement.',
    ar: 'جاري الاستماع... تحدث بوضوح.',
  );

  String get hubSpeakSuccess => _pick(
    en: 'Speech transcribed successfully',
    fr: 'Parole transcrite avec succès',
    ar: 'تم نسخ الكلام بنجاح',
  );

  String get hubSpeakEmpty => _pick(
    en: 'No speech detected. Please try again.',
    fr: 'Aucune parole détectée. Réessaie.',
    ar: 'لم يتم اكتشاف كلام. حاول مرة أخرى.',
  );

  String get hubCancel => _pick(en: 'Cancel', fr: 'Annuler', ar: 'إلغاء');

  String get hubDone => _pick(en: 'Done', fr: 'Terminé', ar: 'تم');

  String hubProcessingProgress(String filename) => _pick(
    en: 'Processing file: $filename',
    fr: 'Traitement du fichier : $filename',
    ar: 'جاري معالجة الملف: $filename',
  );

  String get hubDetectionSuccess => _pick(
    en: 'Text detected successfully',
    fr: 'Texte détecté avec succès',
    ar: 'تم اكتشاف النص بنجاح',
  );

  String get hubImageSuccess => _pick(
    en: 'Image processed successfully',
    fr: 'Image traitée avec succès',
    ar: 'تمت معالجة الصورة بنجاح',
  );

  String hubImageError(String e) => _pick(
    en: 'Error processing image: $e',
    fr: 'Erreur de traitement d image : $e',
    ar: 'خطأ في معالجة الصورة: $e',
  );

  String get hubProcessing =>
      _pick(en: 'Processing...', fr: 'Traitement...', ar: 'جاري المعالجة...');

  String get hubProcessingPDF => _pick(
    en: 'Processing PDF with AI...',
    fr: 'Traitement du PDF par IA...',
    ar: 'جاري معالجة PDF بالذكاء الاصطناعي...',
  );

  String get hubUntitledTask =>
      _pick(en: 'Untitled', fr: 'Sans titre', ar: 'بدون عنوان');

  String get hubSelectSource => _pick(
    en: 'Select Image Source',
    fr: 'Sélectionner la source de l image',
    ar: 'اختر مصدر الصورة',
  );

  String get hubCamera => _pick(en: 'Camera', fr: 'Caméra', ar: 'الكاميرا');

  String get hubGallery => _pick(en: 'Gallery', fr: 'Galerie', ar: 'المعرض');

  String get hubSummarizeHint => _pick(
    en: 'Please enter some text to summarize',
    fr: 'Veuillez saisir un texte à résumer',
    ar: 'يرجى إدخال نص لتلخيصه',
  );

  String get hubGeneratedSummary =>
      _pick(en: 'Generated Summary', fr: 'Résumé généré', ar: 'الملخص الناتج');

  String get hubClose => _pick(en: 'Close', fr: 'Fermer', ar: 'إغلاق');

  String get hubQuizHint => _pick(
    en: 'Please enter some text to generate quiz',
    fr: 'Veuillez saisir un texte pour générer un quiz',
    ar: 'يرجى إدخال نص لإنشاء اختبار',
  );

  String get hubTasksTitle => _pick(en: 'TASKS', fr: 'TÂCHES', ar: 'المهام');

  String get hubStudyTasksTitle =>
      _pick(en: 'Study Tasks', fr: 'Tâches d étude', ar: 'مهام الدراسة');

  String hubMoreTasks(int count) => _pick(
    en: '+$count more tasks',
    fr: '+$count autres tâches',
    ar: '+$count مهام إضافية',
  );

  String get hubAllTasksDone => _pick(
    en: 'All tasks completed!',
    fr: 'Toutes les tâches sont terminées !',
    ar: 'تم إكمال جميع المهام!',
  );

  String hubPendingLabel(int count) => _pick(
    en: '$count PENDING',
    fr: '$count EN ATTENTE',
    ar: '$count قيد الانتظار',
  );

  String quizQuestionCounter(int current, int total) => _pick(
    en: 'Question $current of $total',
    fr: 'Question $current sur $total',
    ar: 'السؤال $current من $total',
  );

  String quizScoreLabel(int score, int total) => _pick(
    en: 'Score: $score/$total',
    fr: 'Score : $score/$total',
    ar: 'النتيجة: $score/$total',
  );

  String get quizCheckAnswer => _pick(
    en: 'Check Answer',
    fr: 'Vérifier la réponse',
    ar: 'تحقق من الإجابة',
  );

  String get quizFinish => _pick(en: 'Finish', fr: 'Terminer', ar: 'إنهاء');

  String get quizNextQuestion =>
      _pick(en: 'Next Question', fr: 'Question suivante', ar: 'السؤال التالي');

  String get quizComplete =>
      _pick(en: 'Quiz Complete!', fr: 'Quiz terminé !', ar: 'اكتمل الاختبار!');

  String quizYourScore(int score, int total) => _pick(
    en: 'Your Score: $score out of $total',
    fr: 'Votre score : $score sur $total',
    ar: 'نتيجتك: $score من $total',
  );

  String get quizPerfectFeedback => _pick(
    en: 'Perfect! You got all questions correct! 🎉',
    fr: 'Parfait ! Vous avez répondu correctement à toutes les questions ! 🎉',
    ar: 'ممتاز! لقد أجبت على جميع الأسئلة بشكل صحيح! 🎉',
  );

  String get quizGreatFeedback =>
      _pick(en: 'Great job! 🌟', fr: 'Beau travail ! 🌟', ar: 'عمل رائع! 🌟');

  String get quizGoodFeedback =>
      _pick(en: 'Good effort! 👍', fr: 'Bon effort ! 👍', ar: 'جهد جيد! 👍');

  String get quizKeepPracticing => _pick(
    en: 'Keep practicing! 📚',
    fr: 'Continuez à vous entraîner ! 📚',
    ar: 'واصل التدريب! 📚',
  );

  String quizLevelUpMessage(int xp) => _pick(
    en: 'Awesome! You leveled up! (+$xp XP)',
    fr: 'Génial ! Vous avez monté de niveau ! (+$xp XP)',
    ar: 'رائع! لقد ارتفع مستواك! (+$xp XP)',
  );

  String quizCorrectXpMessage(int xp) => _pick(
    en: 'Correct! +$xp XP',
    fr: 'Correct ! +$xp XP',
    ar: 'صحيح! +$xp XP',
  );

  String get hubSummaryTitle => _pick(en: 'Summary', fr: 'Résumé', ar: 'ملخص');

  String get hubSummarySubtitle => _pick(
    en: 'Get AI-powered summaries',
    fr: 'Obtenez des résumés par IA',
    ar: 'احصل على ملخصات بالذكاء الاصطناعي',
  );

  String get hubQuizTitle => _pick(en: 'Quiz', fr: 'Quiz', ar: 'اختبار');

  String get hubQuizSubtitle => _pick(
    en: 'Test your knowledge',
    fr: 'Testez vos connaissances',
    ar: 'اختبر معرفتك',
  );

  String get hubDictationTitle =>
      _pick(en: 'Dictation', fr: 'Dictée', ar: 'إملاء');

  String get hubDictationSubtitle => _pick(
    en: 'Practice pronunciation',
    fr: 'Pratiquez la prononciation',
    ar: 'تدرب على النطق',
  );

  String get hubGenerateSummaryAction =>
      _pick(en: 'Generate Summary', fr: 'Générer le résumé', ar: 'إنشاء ملخص');

  String get hubGenerateQuizAction =>
      _pick(en: 'Generate Quiz', fr: 'Générer le quiz', ar: 'إنشاء اختبار');

  String get hubPracticeDictationAction => _pick(
    en: 'Practice Dictation',
    fr: 'Pratiquer la dictée',
    ar: 'ممارسة الإملاء',
  );

  String get signOutDialogTitle =>
      _pick(en: 'Sign out?', fr: 'Se deconnecter ?', ar: 'تسجيل الخروج؟');

  String get signOutDialogMessage => _pick(
    en: 'You can sign back in at any time to keep your progress.',
    fr: 'Tu pourras te reconnecter a tout moment pour garder ta progression.',
    ar: 'يمكنك تسجيل الدخول مجدداً في أي وقت للحفاظ على تقدمك.',
  );

  String get cancelLabel => _pick(en: 'Cancel', fr: 'Annuler', ar: 'إلغاء');

  String get signOutConfirm =>
      _pick(en: 'Sign out', fr: 'Se deconnecter', ar: 'تسجيل الخروج');

  String get noFileSelected => _pick(
    en: 'No file selected.',
    fr: 'Aucun fichier selectionne.',
    ar: 'لم يتم اختيار ملف.',
  );

  String get fileReadFailed => _pick(
    en: 'Could not read the selected file.',
    fr: 'Impossible de lire le fichier selectionne.',
    ar: 'تعذّر قراءة الملف المحدد.',
  );

  String extractTextError(Object error) => _pick(
    en: 'Error extracting text: $error',
    fr: "Erreur d'extraction du texte : $error",
    ar: 'خطأ في استخراج النص: $error',
  );

  String fileLoadError(Object error) => _pick(
    en: 'Error loading file: $error',
    fr: 'Erreur de chargement du fichier : $error',
    ar: 'خطأ في تحميل الملف: $error',
  );

  String get imagePickCancelled => _pick(
    en: 'Image selection was cancelled or blocked.',
    fr: "La selection de l'image a ete annulee ou bloquee.",
    ar: 'تم إلغاء اختيار الصورة أو حظرها.',
  );

  String imageProcessError(Object error) => _pick(
    en: 'Error processing image: $error',
    fr: "Erreur de traitement de l'image : $error",
    ar: 'خطأ في معالجة الصورة: $error',
  );

  String errorWithDetail(Object error) =>
      _pick(en: 'Error: $error', fr: 'Erreur : $error', ar: 'خطأ: $error');

  String get quizGenerateFailed => _pick(
    en: 'Unable to generate quiz. Please try with different text.',
    fr: 'Impossible de generer le quiz. Essaie avec un autre texte.',
    ar: 'تعذّر إنشاء الاختبار. جرّب بنص آخر.',
  );

  String get profileCardTitle => _pick(
    en: 'Profile & Stats',
    fr: 'Profil et statistiques',
    ar: 'الملف والإحصائيات',
  );

  String get profileCardSubtitle => _pick(
    en: 'Your XP, streaks, accuracy and rank',
    fr: 'Ton XP, tes series, ta precision et ton classement',
    ar: 'نقاطك وسلاسلك ودقتك وترتيبك',
  );

  String get profileCardBadge => _pick(en: 'NEW', fr: 'NOUVEAU', ar: 'جديد');

  String get leaderboardCardTitle =>
      _pick(en: 'Leaderboard', fr: 'Classement', ar: 'لوحة المتصدرين');

  String get leaderboardCardSubtitle => _pick(
    en: 'See how you rank against other students',
    fr: 'Vois ton classement parmi les autres eleves',
    ar: 'شاهد ترتيبك بين الطلاب الآخرين',
  );

  String get leaderboardCardBadge =>
      _pick(en: 'CLASS', fr: 'CLASSE', ar: 'الصف');

  String helloUser(String name) => _pick(
    en: 'Hello, $name! 👋',
    fr: 'Bonjour, $name ! 👋',
    ar: 'مرحباً، $name! 👋',
  );

  String dayStreakLabel(int days) => _pick(
    en: '$days day streak',
    fr: 'Serie de $days jours',
    ar: 'سلسلة $days يوم',
  );

  String xpTodayLabel(int xp, int goal) => _pick(
    en: '$xp/$goal XP today',
    fr: "$xp/$goal XP aujourd'hui",
    ar: '$xp/$goal XP اليوم',
  );

  String levelChipLabel(int level) =>
      _pick(en: 'Level $level', fr: 'Niveau $level', ar: 'المستوى $level');

  String get statsLoadError => _pick(
    en: 'Could not load your stats. Pull down to retry.',
    fr: 'Impossible de charger tes statistiques. Tire vers le bas pour reessayer.',
    ar: 'تعذّر تحميل إحصائياتك. اسحب للأسفل لإعادة المحاولة.',
  );

  String get refreshTooltip =>
      _pick(en: 'Refresh', fr: 'Actualiser', ar: 'تحديث');

  String get verifiedLabel => _pick(en: 'Verified', fr: 'Verifie', ar: 'موثّق');

  String totalXpLabel(int xp) =>
      _pick(en: 'Total XP: $xp', fr: 'XP total : $xp', ar: 'إجمالي XP: $xp');

  String get currentStreakLabel =>
      _pick(en: 'Current Streak', fr: 'Serie actuelle', ar: 'السلسلة الحالية');

  String get longestStreakLabel =>
      _pick(en: 'Longest Streak', fr: 'Plus longue serie', ar: 'أطول سلسلة');

  String daysCount(int days) =>
      _pick(en: '$days days', fr: '$days jours', ar: '$days يوم');

  String get todayXpLabel =>
      _pick(en: "Today's XP", fr: 'XP du jour', ar: 'XP اليوم');

  String get bestScoreLabel =>
      _pick(en: 'Best score', fr: 'Meilleur score', ar: 'أفضل نتيجة');

  String get dictationSessionsLabel => _pick(
    en: 'Dictation Sessions',
    fr: 'Seances de dictee',
    ar: 'جلسات الإملاء',
  );

  String get achievementsTitle =>
      _pick(en: 'Achievements', fr: 'Realisations', ar: 'الإنجازات');

  String get achievementsEmptyNote => _pick(
    en: 'Achievements will appear as you learn.',
    fr: 'Les realisations apparaitront au fur et a mesure.',
    ar: 'ستظهر الإنجازات مع تقدمك في التعلم.',
  );

  String get leaderboardLoadError => _pick(
    en: 'Could not load the leaderboard. Pull down to retry.',
    fr: 'Impossible de charger le classement. Tire vers le bas pour reessayer.',
    ar: 'تعذّر تحميل لوحة المتصدرين. اسحب للأسفل لإعادة المحاولة.',
  );

  String get noScoresYet => _pick(
    en: 'No scores yet. Be the first!',
    fr: 'Pas encore de scores. Sois le premier !',
    ar: 'لا توجد نتائج بعد. كن الأول!',
  );

  String levelShortLabel(int level) =>
      _pick(en: 'Lv $level', fr: 'Niv. $level', ar: 'مستوى $level');

  String get appTagline => _pick(
    en: 'Learn smarter, every day',
    fr: 'Apprends mieux, chaque jour',
    ar: 'تعلّم بذكاء كل يوم',
  );

  String get taskReminderTitle =>
      _pick(en: 'Task Reminder', fr: 'Rappel de tache', ar: 'تذكير بمهمة');

  String taskDueSoon(String title) => _pick(
    en: 'Your task "$title" is due soon!',
    fr: 'Ta tache "$title" arrive bientot !',
    ar: 'مهمتك "$title" موعداها قريباً!',
  );

  String get taskRemindersChannel => _pick(
    en: 'Task Reminders',
    fr: 'Rappels de taches',
    ar: 'تذكيرات المهام',
  );

  String get taskRemindersChannelDescription => _pick(
    en: 'Notifications for student tasks and reminders',
    fr: 'Notifications pour les taches et rappels de l eleve',
    ar: 'إشعارات مهام وتذكيرات الطالب',
  );

  String get dismissLabel => _pick(en: 'Dismiss', fr: 'Ignorer', ar: 'تجاهل');

  String get trayShowApp => _pick(en: 'Show App', fr: 'Afficher', ar: 'إظهار');

  String get trayHideApp => _pick(en: 'Hide App', fr: 'Masquer', ar: 'إخفاء');

  String get trayExit => _pick(en: 'Exit', fr: 'Quitter', ar: 'خروج');

  String get testReminderTitle =>
      _pick(en: 'Test Reminder', fr: 'Rappel de test', ar: 'تذكير تجريبي');

  String get testReminderScheduled => _pick(
    en: 'Test reminder scheduled for 10 seconds from now.',
    fr: 'Rappel de test planifie dans 10 secondes.',
    ar: 'تم جدولة تذكير تجريبي بعد 10 ثوانٍ.',
  );

  String get testReminderFailed => _pick(
    en: 'Failed to schedule test reminder.',
    fr: 'Echec de la planification du rappel de test.',
    ar: 'فشل جدولة التذكير التجريبي.',
  );

  String get testReminderButton => _pick(
    en: 'Test Reminder (10 sec)',
    fr: 'Rappel de test (10 sec)',
    ar: 'تذكير تجريبي (10 ثوانٍ)',
  );

  String get testReminderBody => _pick(
    en: 'Notifications are working on this device.',
    fr: 'Les notifications fonctionnent sur cet appareil.',
    ar: 'الإشعارات تعمل على هذا الجهاز.',
  );

  String get testReminderPermissionDenied => _pick(
    en: 'Notifications are blocked. Enable them in Settings > Apps > Smart Student AI > Notifications.',
    fr: 'Les notifications sont bloquees. Active-les dans Parametres > Applications > Smart Student AI > Notifications.',
    ar: 'الإشعارات محظورة. فعّلها من الإعدادات > التطبيقات > Smart Student AI > الإشعارات.',
  );

  String get plannerReminderNotScheduled => _pick(
    en: 'Task saved, but its reminder could not be scheduled. Allow notifications for this app.',
    fr: 'Tache enregistree, mais son rappel n a pas pu etre planifie. Autorise les notifications.',
    ar: 'تم حفظ المهمة، لكن تعذر جدولة تذكيرها. اسمح بالإشعارات لهذا التطبيق.',
  );

  /* ------------------------------------------------------------------ */
  /* Auth                                                               */
  /* ------------------------------------------------------------------ */

  String authCodeEmailed(String email) => _pick(
    en: 'Enter the 6-digit code we emailed to $email.',
    fr: 'Entre le code a 6 chiffres envoye par e-mail a $email.',
    ar: 'أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى $email.',
  );

  String authSignInCodeEmailed(String email) => _pick(
    en: 'We emailed a 6-digit sign-in code to $email.',
    fr: 'Nous avons envoye un code de connexion a 6 chiffres a $email.',
    ar: 'أرسلنا رمز دخول مكوّن من 6 أرقام إلى $email.',
  );

  String get authEnterCode => _pick(
    en: 'Please enter the 6-digit code.',
    fr: 'Veuillez saisir le code a 6 chiffres.',
    ar: 'يرجى إدخال الرمز المكوّن من 6 أرقام.',
  );

  String get authResetCodeSent => _pick(
    en: 'If that email exists, a reset code has been sent.',
    fr: "Si cet e-mail existe, un code de reinitialisation a ete envoye.",
    ar: 'إذا كان هذا البريد موجوداً، فقد أرسلنا رمز إعادة التعيين.',
  );

  String get authPasswordUpdated => _pick(
    en: 'Password updated. Please sign in.',
    fr: 'Mot de passe mis a jour. Connecte-toi.',
    ar: 'تم تحديث كلمة المرور. سجّل الدخول من فضلك.',
  );

  String get authNewCodeOnWay => _pick(
    en: 'A new code is on its way.',
    fr: 'Un nouveau code est en route.',
    ar: 'رمز جديد في الطريق إليك.',
  );

  String get authHeroTitle => _pick(
    en: 'Study smarter,\nnot harder.',
    fr: 'Etudie mieux,\npas plus.',
    ar: 'ادرس بذكاء،\nلا بجهد أكثر.',
  );

  String get authHeroSubtitle => _pick(
    en:
        'Your AI study partner for dictation and\n'
        'everyday progress — synced across all your devices.',
    fr:
        'Ton partenaire d etude IA pour la dictee et\n'
        'tes progres quotidiens — synchronise sur tous tes appareils.',
    ar:
        'شريكك الذكي في المذاكرة والإملاء\n'
        'والتقدّم اليومي — متزامن على كل أجهزتك.',
  );

  String get authFeature1Title => _pick(
    en: 'AI study tools that adapt to you',
    fr: "Des outils d etude IA qui s adaptent a toi",
    ar: 'أدوات مذاكرة ذكية تناسبك',
  );

  String get authFeature1Subtitle => _pick(
    en: 'Summaries, quizzes and flashcards in seconds',
    fr: 'Resumes, quiz et fiches en quelques secondes',
    ar: 'ملخصات وأسئلة وبطاقات في ثوانٍ',
  );

  String get authFeature2Title => _pick(
    en: 'Dictation with instant feedback',
    fr: 'Dictee avec retour instantane',
    ar: 'إملاء مع تغذية راجعة فورية',
  );

  String get authFeature2Subtitle => _pick(
    en: 'AI picks the passage, you type and improve',
    fr: "L IA choisit le texte, tu tapes et tu progresses",
    ar: 'الذكاء الاصطناعي يختار النص، تكتب وتتحسن',
  );

  String get authFeature3Title => _pick(
    en: 'XP, levels and streaks',
    fr: 'XP, niveaux et series',
    ar: 'نقاط ومستويات وسلاسل يومية',
  );

  String get authFeature3Subtitle => _pick(
    en: 'Stay motivated with daily goals and leaderboards',
    fr: 'Reste motive avec des objectifs quotidiens et des classements',
    ar: 'حافظ على حماسك بأهداف يومية ولوحات صدارة',
  );

  String get authSecureSignIn => _pick(
    en: 'Secure sign-in — every login is confirmed with a one-time email code.',
    fr: 'Connexion securisee — chaque connexion est confirmee par un code e-mail unique.',
    ar: 'دخول آمن — يُؤكَّد كل تسجيل دخول برمز بريد إلكتروني لمرة واحدة.',
  );

  String get authSignInTitle =>
      _pick(en: 'Welcome back', fr: 'Bon retour', ar: 'أهلاً بعودتك');

  String get authSignInSubtitle => _pick(
    en: 'Sign in to continue your learning journey.',
    fr: 'Connecte-toi pour continuer ton parcours d apprentissage.',
    ar: 'سجّل الدخول لمتابعة رحلتك التعليمية.',
  );

  String get authSignUpTitle =>
      _pick(en: 'Create your account', fr: 'Cree ton compte', ar: 'أنشئ حسابك');

  String get authSignUpSubtitle => _pick(
    en: 'Join thousands of students learning smarter — it\'s free.',
    fr: 'Rejoins des milliers d eleves qui apprennent mieux — c est gratuit.',
    ar: 'انضم إلى آلاف الطلاب الذين يتعلمون بذكاء — مجاناً.',
  );

  String get authVerifyTitle => _pick(
    en: 'Verify your email',
    fr: 'Verifie ton e-mail',
    ar: 'أكّد بريدك الإلكتروني',
  );

  String get authVerifySubtitle => _pick(
    en: 'We sent a 6-digit code to your inbox to confirm your account.',
    fr: 'Nous avons envoye un code a 6 chiffres dans ta boite pour confirmer ton compte.',
    ar: 'أرسلنا رمزًا من 6 أرقام إلى بريدك لتأكيد حسابك.',
  );

  String get authLoginOtpTitle => _pick(
    en: 'Check your inbox',
    fr: 'Verifie ta boite mail',
    ar: 'تحقق من بريدك',
  );

  String get authLoginOtpSubtitle => _pick(
    en: 'Every sign-in is confirmed by email. Enter the code we just sent you.',
    fr: 'Chaque connexion est confirmee par e-mail. Saisis le code que nous venons d envoyer.',
    ar: 'كل تسجيل دخول يُؤكَّد عبر البريد. أدخل الرمز الذي أرسلناه للتو.',
  );

  String get authForgotTitle => _pick(
    en: 'Forgot your password?',
    fr: 'Mot de passe oublie ?',
    ar: 'هل نسيت كلمة المرور؟',
  );

  String get authForgotSubtitle => _pick(
    en: 'Enter your email and we will send you a reset code.',
    fr: 'Saisis ton e-mail et nous t enverrons un code de reinitialisation.',
    ar: 'أدخل بريدك وسنرسل لك رمز إعادة التعيين.',
  );

  String get authResetTitle => _pick(
    en: 'Set a new password',
    fr: 'Definis un nouveau mot de passe',
    ar: 'عيّن كلمة مرور جديدة',
  );

  String get authResetSubtitle => _pick(
    en: 'Enter the code from your inbox and choose a new password.',
    fr: 'Saisis le code de ta boite mail et choisis un nouveau mot de passe.',
    ar: 'أدخل الرمز من بريدك واختر كلمة مرور جديدة.',
  );

  String get emailLabel =>
      _pick(en: 'Email address', fr: 'Adresse e-mail', ar: 'البريد الإلكتروني');

  String get passwordLabel =>
      _pick(en: 'Password', fr: 'Mot de passe', ar: 'كلمة المرور');

  String get fullNameLabel =>
      _pick(en: 'Full name', fr: 'Nom complet', ar: 'الاسم الكامل');

  String get newPasswordLabel => _pick(
    en: 'New password',
    fr: 'Nouveau mot de passe',
    ar: 'كلمة مرور جديدة',
  );

  String get emailRequired => _pick(
    en: 'Please enter your email',
    fr: 'Veuillez saisir ton e-mail',
    ar: 'يرجى إدخال بريدك الإلكتروني',
  );

  String get emailInvalid => _pick(
    en: 'That email does not look right',
    fr: 'Cet e-mail ne semble pas valide',
    ar: 'هذا البريد الإلكتروني غير صحيح',
  );

  String get passwordRequired => _pick(
    en: 'Please enter your password',
    fr: 'Veuillez saisir ton mot de passe',
    ar: 'يرجى إدخال كلمة المرور',
  );

  String get passwordMinLength => _pick(
    en: 'Use at least 8 characters',
    fr: 'Utilise au moins 8 caracteres',
    ar: 'استخدم 8 أحرف على الأقل',
  );

  String get nameRequired => _pick(
    en: 'Please enter your name',
    fr: 'Veuillez saisir ton nom',
    ar: 'يرجى إدخال اسمك',
  );

  String get continueButton =>
      _pick(en: 'Continue', fr: 'Continuer', ar: 'متابعة');

  String get createAccountButton =>
      _pick(en: 'Create account', fr: 'Creer un compte', ar: 'إنشاء حساب');

  String get verifyContinueButton => _pick(
    en: 'Verify and continue',
    fr: 'Verifier et continuer',
    ar: 'تأكيد والمتابعة',
  );

  String get sendResetCodeButton => _pick(
    en: 'Send reset code',
    fr: 'Envoyer le code',
    ar: 'إرسال رمز إعادة التعيين',
  );

  String get setNewPasswordButton => _pick(
    en: 'Set new password',
    fr: 'Definir le mot de passe',
    ar: 'تعيين كلمة مرور جديدة',
  );

  String get forgotPasswordLink => _pick(
    en: 'Forgot password?',
    fr: 'Mot de passe oublie ?',
    ar: 'نسيت كلمة المرور؟',
  );

  String get newHereLabel =>
      _pick(en: 'New here?', fr: 'Nouveau ici ?', ar: 'جديد هنا؟');

  String get createAccountLink =>
      _pick(en: 'Create an account', fr: 'Creer un compte', ar: 'أنشئ حساباً');

  String get haveAccountAlready => _pick(
    en: 'Already have an account?',
    fr: 'Tu as deja un compte ?',
    ar: 'لديك حساب بالفعل؟',
  );

  String get signInLink =>
      _pick(en: 'Sign in', fr: 'Se connecter', ar: 'تسجيل الدخول');

  String get resendCodeButton =>
      _pick(en: 'Resend code', fr: 'Renvoyer le code', ar: 'إعادة إرسال الرمز');

  String get useDifferentAccount => _pick(
    en: 'Use a different account',
    fr: 'Utiliser un autre compte',
    ar: 'استخدم حساباً آخر',
  );

  String get backButton => _pick(en: 'Back', fr: 'Retour', ar: 'رجوع');

  String get backToSignInButton => _pick(
    en: 'Back to sign in',
    fr: 'Retour a la connexion',
    ar: 'العودة لتسجيل الدخول',
  );

  String get showPasswordTooltip => _pick(
    en: 'Show password',
    fr: 'Afficher le mot de passe',
    ar: 'إظهار كلمة المرور',
  );

  String get hidePasswordTooltip => _pick(
    en: 'Hide password',
    fr: 'Masquer le mot de passe',
    ar: 'إخفاء كلمة المرور',
  );

  String get strengthWeak => _pick(en: 'Weak', fr: 'Faible', ar: 'ضعيفة');

  String get strengthGood => _pick(en: 'Good', fr: 'Correct', ar: 'جيدة');

  String get strengthStrong => _pick(en: 'Strong', fr: 'Solide', ar: 'قوية');

  String get otpPasteTip => _pick(
    en: 'Tip: you can paste the whole code.',
    fr: 'Astuce : tu peux coller le code entier.',
    ar: 'نصيحة: يمكنك لصق الرمز بالكامل.',
  );

  String get badgeSignIn => _pick(en: 'Sign in', fr: 'Connexion', ar: 'دخول');

  String get badgeNewAccount =>
      _pick(en: 'New account', fr: 'Nouveau compte', ar: 'حساب جديد');

  String get badgeEmailVerification => _pick(
    en: 'Email verification',
    fr: 'Verification e-mail',
    ar: 'تأكيد البريد',
  );

  String get badgeTwoStepSignIn => _pick(
    en: 'Two-step sign-in',
    fr: 'Connexion en 2 etapes',
    ar: 'دخول بخطوتين',
  );

  String get badgeAccountRecovery => _pick(
    en: 'Account recovery',
    fr: 'Recuperation de compte',
    ar: 'استعادة الحساب',
  );

  String get badgeNewPassword => _pick(
    en: 'New password',
    fr: 'Nouveau mot de passe',
    ar: 'كلمة مرور جديدة',
  );

  /* ------------------------------------------------------------------ */
  /* Service errors (usable without a BuildContext)                     */
  /* ------------------------------------------------------------------ */

  String get aiUnavailableError => _pick(
    en: 'AI service unavailable.',
    fr: 'Service IA indisponible.',
    ar: 'خدمة الذكاء الاصطناعي غير متاحة.',
  );

  String fileNotFoundFmt(String format) => _pick(
    en: '$format file not found.',
    fr: 'Fichier $format introuvable.',
    ar: 'الملف $format غير موجود.',
  );

  String pdfUploadError(int status) => _pick(
    en: 'Could not upload to PDF.co (HTTP $status).',
    fr: "Impossible d'envoyer vers PDF.co (HTTP $status).",
    ar: 'تعذّر الرفع إلى PDF.co (HTTP $status).',
  );

  String wordToPdfError(int status) => _pick(
    en: 'Could not convert Word to PDF (HTTP $status).',
    fr: 'Impossible de convertir Word en PDF (HTTP $status).',
    ar: 'تعذّر تحويل Word إلى PDF (HTTP $status).',
  );

  String get pdfDownloadOutputError => _pick(
    en: 'Could not download the text output from PDF.co.',
    fr: 'Impossible de telecharger le texte depuis PDF.co.',
    ar: 'تعذّر تنزيل النص من PDF.co.',
  );

  String get pdfNoContentError => _pick(
    en: 'No readable text found. Scanned pages need OCR.',
    fr: "Aucun texte lisible trouvé. Les pages scannées nécessitent l'OCR.",
    ar: 'لم يُعثر على نص مقروء. الصفحات الممسوحة تحتاج إلى OCR.',
  );

  String pdfToTextError(int status) => _pick(
    en: 'Could not extract the text (HTTP $status).',
    fr: "Impossible d'extraire le texte (HTTP $status).",
    ar: 'تعذّر استخراج النص (HTTP $status).',
  );

  String get textFileNotFound => _pick(
    en: 'Text file not found.',
    fr: 'Fichier texte introuvable.',
    ar: 'الملف النصي غير موجود.',
  );

  String readFileError(Object error) => _pick(
    en: 'Could not read the text file: $error',
    fr: 'Impossible de lire le fichier texte : $error',
    ar: 'تعذّر قراءة الملف النصي: $error',
  );

  String textExtractionError(Object error) => _pick(
    en: 'Could not extract the text: $error',
    fr: 'Impossible d extraire le texte : $error',
    ar: 'تعذّر استخراج النص: $error',
  );

  String get noReadableText => _pick(
    en: 'No readable text could be extracted from this document.',
    fr: "Impossible d extraire du texte lisible de ce document.",
    ar: 'تعذّر استخراج نص مقروء من هذا المستند.',
  );

  String processSummaryError(Object error) => _pick(
    en: 'Could not process the document summary: $error',
    fr: 'Impossible de traiter le resume du document : $error',
    ar: 'تعذّر معالجة ملخص المستند: $error',
  );

  String get imageFileNotFound => _pick(
    en: 'Image file not found.',
    fr: 'Fichier image introuvable.',
    ar: 'ملف الصورة غير موجود.',
  );

  String ocrHttpError(int status) => _pick(
    en: 'AI OCR error (HTTP $status).',
    fr: 'Erreur OCR IA (HTTP $status).',
    ar: 'خطأ OCR الذكي (HTTP $status).',
  );

  String get ocrServiceUnavailable => _pick(
    en: 'Text recognition is unavailable right now. Please try again in a moment.',
    fr: "La reconnaissance de texte est indisponible pour le moment. Réessayez dans un instant.",
    ar: 'التعرف على النص غير متاح الآن. يرجى المحاولة بعد قليل.',
  );

  String ocrException(Object error) => _pick(
    en: 'AI OCR failed: $error',
    fr: "Echec de l OCR IA : $error",
    ar: 'فشل OCR الذكي: $error',
  );

  String get audioFileNotFound => _pick(
    en: 'Audio file not found.',
    fr: 'Fichier audio introuvable.',
    ar: 'الملف الصوتي غير موجود.',
  );

  String get transcriptionFailed => _pick(
    en: 'Transcription failed. Please try again or use manual entry.',
    fr: 'La transcription a echoue. Reessaie ou utilise la saisie manuelle.',
    ar: 'فشل التفريغ الصوتي. حاول مرة أخرى أو استخدم الإدخال اليدوي.',
  );

  String audioException(Object error) => _pick(
    en: 'Speech recognition failed: $error',
    fr: "Echec de la reconnaissance vocale : $error",
    ar: 'فشل التعرّف على الصوت: $error',
  );

  String get summaryGenerateFailed => _pick(
    en: 'Unable to generate summary.',
    fr: 'Impossible de generer le resume.',
    ar: 'تعذّر إنشاء الملخص.',
  );

  String summaryError(Object error) => _pick(
    en: 'Could not generate the summary: $error',
    fr: 'Impossible de generer le resume : $error',
    ar: 'تعذّر إنشاء الملخص: $error',
  );

  String get dictationPassageTitle =>
      _pick(en: 'Dictation passage', fr: 'Extrait de dictee', ar: 'نص الإملاء');

  String get authServerError => _pick(
    en: 'Could not reach the server. Check your connection and try again.',
    fr: 'Impossible de joindre le serveur. Verifie ta connexion et reessaie.',
    ar: 'تعذّر الوصول إلى الخادم. تحقق من اتصالك وحاول مرة أخرى.',
  );

  String get authConfirmEmailFirst => _pick(
    en: 'Please confirm your email first.',
    fr: 'Confirme d abord ton e-mail.',
    ar: 'يرجى تأكيد بريدك الإلكتروني أولاً.',
  );

  String get authSomethingWrong => _pick(
    en: 'Something went wrong. Please try again.',
    fr: 'Quelque chose s est mal passe. Reessaie.',
    ar: 'حدث خطأ ما. حاول مرة أخرى.',
  );

  String get micPermissionDenied => _pick(
    en: 'Microphone permission denied. Please grant permission in settings.',
    fr: 'Permission du micro refusee. Accorde-la dans les parametres.',
    ar: 'تم رفض إذن الميكروفون. منح الإذن من الإعدادات.',
  );

  String fatalStartupError(Object error) => _pick(
    en: 'Fatal error during app startup: $error',
    fr: 'Erreur fatale au demarrage de l application : $error',
    ar: 'خطأ فادح أثناء تشغيل التطبيق: $error',
  );

  String get updateDialogTitle => _pick(
    en: 'A new version is available',
    fr: 'Une nouvelle version est disponible',
    ar: 'يتوفر إصدار جديد',
  );

  String updateDialogBody(String latest, String current) => _pick(
    en: 'Version $latest is ready (you have $current). Update the app to continue.',
    fr: 'La version $latest est disponible (tu as $current). Mets a jour pour continuer.',
    ar: 'الإصدار $latest جاهز (لديك $current). حدّث التطبيق للمتابعة.',
  );

  String get updateNowButton =>
      _pick(en: 'Update now', fr: 'Mettre a jour', ar: 'تحديث الآن');

  String get updateDownloadingLabel => _pick(
    en: 'Downloading update...',
    fr: 'Telechargement de la mise a jour...',
    ar: 'جارٍ تنزيل التحديث...',
  );

  String get updatePreparingLabel => _pick(
    en: 'Preparing update...',
    fr: 'Preparation de la mise a jour...',
    ar: 'جارٍ تحضير التحديث...',
  );

  String get updateReadyText => _pick(
    en: 'Installing the update...',
    fr: 'Installation de la mise a jour...',
    ar: 'جارٍ تثبيت التحديث...',
  );

  String get updatePermissionText => _pick(
    en: 'Allow Smart Student AI to install the update, then come back.',
    fr: 'Autorisez Smart Student AI a installer la mise a jour puis revenez.',
    ar: 'اسمح لـ Smart Student AI بتثبيت التحديث ثم عد.',
  );

  String get updatePermissionButton =>
      _pick(en: 'Allow install', fr: 'Autoriser', ar: 'السماح');

  String get updateInstallButton =>
      _pick(en: 'Install', fr: 'Installer', ar: 'تثبيت');

  String get updateFailedText => _pick(
    en: 'The update could not be prepared. Check your connection and retry.',
    fr: 'La mise a jour n a pas pu etre preparee. Verifiez la connexion et reessayez.',
    ar: 'تعذّر تحضير التحديث. تحقق من الاتصال وأعد المحاولة.',
  );

  String get updateRetryButton =>
      _pick(en: 'Retry', fr: 'Reessayer', ar: 'إعادة المحاولة');

  String _pick({required String en, required String fr, required String ar}) {
    return switch (language) {
      AppLanguage.english => en,
      AppLanguage.french => fr,
      AppLanguage.arabic => ar,
    };
  }
}
