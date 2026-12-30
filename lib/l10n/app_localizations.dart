import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// Application name shown in the app bar and task switcher.
  ///
  /// In en, this message translates to:
  /// **'FusionReflow'**
  String get appTitle;

  /// Title of the debug-only hyphenation spike screen.
  ///
  /// In en, this message translates to:
  /// **'Soft hyphen spike'**
  String get spikeHyphenTitle;

  /// Label of the width slider on the debug spike screen.
  ///
  /// In en, this message translates to:
  /// **'Width: {width} px'**
  String spikeWidthLabel(int width);

  /// No description provided for @spikeJustify.
  ///
  /// In en, this message translates to:
  /// **'Justify text'**
  String get spikeJustify;

  /// No description provided for @spikeOpenButton.
  ///
  /// In en, this message translates to:
  /// **'Hyphenation spike (debug)'**
  String get spikeOpenButton;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get navBookmarks;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @sectionComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get sectionComingSoon;

  /// No description provided for @startupErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the app'**
  String get startupErrorTitle;

  /// No description provided for @startupErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Please try again. Your books are safe.'**
  String get startupErrorMessage;

  /// No description provided for @startupRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get startupRetry;

  /// Book counter in the library header.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} book} other{{count} books}}'**
  String libraryBookCount(int count);

  /// No description provided for @librarySortRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get librarySortRecent;

  /// No description provided for @librarySortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get librarySortTitle;

  /// No description provided for @librarySortAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get librarySortAuthor;

  /// No description provided for @libraryContinueReading.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get libraryContinueReading;

  /// No description provided for @libraryRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get libraryRead;

  /// No description provided for @libraryStatusNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get libraryStatusNew;

  /// No description provided for @libraryStatusFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get libraryStatusFinished;

  /// No description provided for @libraryPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String libraryPercent(int percent);

  /// Shown instead of an empty book title.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get libraryUntitled;

  /// No description provided for @bookFormatPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get bookFormatPdf;

  /// No description provided for @bookFormatEpub.
  ///
  /// In en, this message translates to:
  /// **'EPUB'**
  String get bookFormatEpub;

  /// No description provided for @bookFormatFb2.
  ///
  /// In en, this message translates to:
  /// **'FB2'**
  String get bookFormatFb2;

  /// No description provided for @bookFormatFb2Zip.
  ///
  /// In en, this message translates to:
  /// **'FB2.ZIP'**
  String get bookFormatFb2Zip;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No books yet'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add an EPUB or FB2 file. Books are read on your device and never sent anywhere.'**
  String get libraryEmptyMessage;

  /// No description provided for @libraryEmptyMessageWithPdf.
  ///
  /// In en, this message translates to:
  /// **'Add a PDF, EPUB, or FB2 file. Books stay on your device and are never uploaded.'**
  String get libraryEmptyMessageWithPdf;

  /// No description provided for @libraryEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Tap “Add” in the bottom right'**
  String get libraryEmptyHint;

  /// No description provided for @libraryEmptyFormats.
  ///
  /// In en, this message translates to:
  /// **'EPUB · FB2 · FB2.ZIP'**
  String get libraryEmptyFormats;

  /// No description provided for @libraryEmptyFormatsWithPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF · EPUB · FB2 · FB2.ZIP'**
  String get libraryEmptyFormatsWithPdf;

  /// No description provided for @libraryAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get libraryAdd;

  /// No description provided for @libraryAddSemantics.
  ///
  /// In en, this message translates to:
  /// **'Add a book'**
  String get libraryAddSemantics;

  /// No description provided for @libraryLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the library'**
  String get libraryLoadError;

  /// No description provided for @libraryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get libraryRetry;

  /// No description provided for @libraryDebugMenu.
  ///
  /// In en, this message translates to:
  /// **'Debug'**
  String get libraryDebugMenu;

  /// No description provided for @importBusy.
  ///
  /// In en, this message translates to:
  /// **'Wait until the book is added'**
  String get importBusy;

  /// No description provided for @importProgress.
  ///
  /// In en, this message translates to:
  /// **'Converting · {done} of {total}'**
  String importProgress(int done, int total);

  /// No description provided for @importCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get importCancel;

  /// No description provided for @importPdfLaterTitle.
  ///
  /// In en, this message translates to:
  /// **'PDF will be available later'**
  String get importPdfLaterTitle;

  /// No description provided for @importPdfLaterMessage.
  ///
  /// In en, this message translates to:
  /// **'PDF to book conversion is coming in a future update. EPUB and FB2 already open and read.'**
  String get importPdfLaterMessage;

  /// Skipped PDF: size and a note that it was not added.
  ///
  /// In en, this message translates to:
  /// **'PDF · {size} · not added to the library'**
  String importPdfLaterFile(String size);

  /// No description provided for @importPdfLaterFileNoSize.
  ///
  /// In en, this message translates to:
  /// **'PDF · not added to the library'**
  String get importPdfLaterFileNoSize;

  /// No description provided for @importPickEpubOrFb2.
  ///
  /// In en, this message translates to:
  /// **'Choose EPUB or FB2'**
  String get importPickEpubOrFb2;

  /// No description provided for @importGotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get importGotIt;

  /// No description provided for @importUnsupportedTitle.
  ///
  /// In en, this message translates to:
  /// **'This format is not supported'**
  String get importUnsupportedTitle;

  /// No description provided for @importUnsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'The app reads EPUB, FB2 and FB2.ZIP. PDF is coming later; DOCX and MOBI can be converted to EPUB.'**
  String get importUnsupportedMessage;

  /// No description provided for @importUnreadableTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the file'**
  String get importUnreadableTitle;

  /// No description provided for @importUnreadableMessage.
  ///
  /// In en, this message translates to:
  /// **'The file is damaged or not fully downloaded. Download it again and add it once more.'**
  String get importUnreadableMessage;

  /// No description provided for @importPickOther.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get importPickOther;

  /// No description provided for @importNoAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'No access to the file'**
  String get importNoAccessTitle;

  /// No description provided for @importNoAccessMessage.
  ///
  /// In en, this message translates to:
  /// **'The file was moved or deleted. Choose it again.'**
  String get importNoAccessMessage;

  /// No description provided for @importPickFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get importPickFile;

  /// No description provided for @importCancelledTitle.
  ///
  /// In en, this message translates to:
  /// **'Adding cancelled'**
  String get importCancelledTitle;

  /// No description provided for @importCancelledMessage.
  ///
  /// In en, this message translates to:
  /// **'The book was not saved. You can add it again.'**
  String get importCancelledMessage;

  /// No description provided for @importRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get importRetry;

  /// No description provided for @importClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get importClose;

  /// File size in mebibytes, one decimal digit.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String fileSizeMb(double size);

  /// No description provided for @readerOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the book'**
  String get readerOpenFailed;

  /// No description provided for @readerBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get readerBack;

  /// No description provided for @readerChapterOf.
  ///
  /// In en, this message translates to:
  /// **'Chapter {index} of {count}'**
  String readerChapterOf(int index, int count);

  /// No description provided for @readerPageOf.
  ///
  /// In en, this message translates to:
  /// **'{index} of {count}'**
  String readerPageOf(int index, int count);

  /// No description provided for @readerPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String readerPercent(int percent);

  /// No description provided for @readerSavePositionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your reading position'**
  String get readerSavePositionFailed;

  /// No description provided for @readerBookNotFound.
  ///
  /// In en, this message translates to:
  /// **'Book not found'**
  String get readerBookNotFound;

  /// No description provided for @readerBackToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Back to library'**
  String get readerBackToLibrary;

  /// No description provided for @readerPageOfApprox.
  ///
  /// In en, this message translates to:
  /// **'~{index} of ~{count}'**
  String readerPageOfApprox(int index, int count);

  /// No description provided for @readerPageApprox.
  ///
  /// In en, this message translates to:
  /// **'~{page}'**
  String readerPageApprox(int page);

  /// No description provided for @readerControlsStatus.
  ///
  /// In en, this message translates to:
  /// **'Chapter {index} of {count} · {percent}% read'**
  String readerControlsStatus(int index, int count, int percent);

  /// No description provided for @readerControlsStatusPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% read'**
  String readerControlsStatusPercent(int percent);

  /// No description provided for @readerToc.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get readerToc;

  /// No description provided for @readerTocEmpty.
  ///
  /// In en, this message translates to:
  /// **'This book has no table of contents'**
  String get readerTocEmpty;

  /// No description provided for @readerTocClose.
  ///
  /// In en, this message translates to:
  /// **'Close contents'**
  String get readerTocClose;

  /// No description provided for @readerTocExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand section'**
  String get readerTocExpand;

  /// No description provided for @readerTocCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse section'**
  String get readerTocCollapse;

  /// No description provided for @readerProgressSliderLabel.
  ///
  /// In en, this message translates to:
  /// **'Jump to page'**
  String get readerProgressSliderLabel;

  /// No description provided for @pageCountProgress.
  ///
  /// In en, this message translates to:
  /// **'Pages · {done} of {total}'**
  String pageCountProgress(int done, int total);

  /// No description provided for @importSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a book'**
  String get importSheetTitle;

  /// No description provided for @importSheetFormats.
  ///
  /// In en, this message translates to:
  /// **'EPUB, FB2, FB2.ZIP'**
  String get importSheetFormats;

  /// No description provided for @importSheetFormatsWithPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF, EPUB, FB2, FB2.ZIP'**
  String get importSheetFormatsWithPdf;

  /// No description provided for @importSheetNote.
  ///
  /// In en, this message translates to:
  /// **'The book is stored in the app; the original file isn\'t needed after adding.'**
  String get importSheetNote;

  /// No description provided for @importPickFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the file picker'**
  String get importPickFailed;

  /// Semantics label of the book actions dialog.
  ///
  /// In en, this message translates to:
  /// **'Book actions'**
  String get bookActionsTitle;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Book info'**
  String get bookActionDetails;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Delete book'**
  String get bookActionDelete;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bookActionClose;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Delete the book?'**
  String get bookDeleteTitle;

  /// Delete confirmation text.
  ///
  /// In en, this message translates to:
  /// **'“{title}” will be removed from the library along with reading progress. The original file on your phone stays unchanged.'**
  String bookDeleteMessage(String title);

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bookDeleteCancel;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bookDeleteConfirm;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Book deleted'**
  String get bookDeleted;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t delete the book'**
  String get bookDeleteFailed;

  /// Semantics label of the back button on the book card.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get bookBack;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Author unknown'**
  String get bookNoAuthor;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get bookNotStarted;

  /// Reading progress label on the book card.
  ///
  /// In en, this message translates to:
  /// **'{percent}% read'**
  String bookReadPercent(int percent);

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get bookFinished;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Start reading'**
  String get bookStartReading;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get bookContinueReading;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'About this book'**
  String get bookAbout;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get bookReadMore;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'The file has no description.'**
  String get bookNoDescription;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Taken from the file’s metadata and shown as is.'**
  String get bookDescriptionNote;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bookDescriptionClose;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get bookDetailsTitle;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get bookDetailFormat;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get bookDetailSize;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get bookDetailLanguage;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get bookDetailAdded;

  /// Book actions and details screen text.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get bookLanguageUnknown;

  /// No description provided for @notificationConverting.
  ///
  /// In en, this message translates to:
  /// **'Converting…'**
  String get notificationConverting;

  /// No description provided for @notificationConvertingProgress.
  ///
  /// In en, this message translates to:
  /// **'Converting · {done} of {total}'**
  String notificationConvertingProgress(int done, int total);

  /// No description provided for @notificationPageCountProgress.
  ///
  /// In en, this message translates to:
  /// **'Counting pages · {done} of {total}'**
  String notificationPageCountProgress(int done, int total);

  /// No description provided for @notificationCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get notificationCancel;

  /// No description provided for @notificationBookReady.
  ///
  /// In en, this message translates to:
  /// **'Book is ready'**
  String get notificationBookReady;

  /// No description provided for @notificationImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add book'**
  String get notificationImportFailed;

  /// No description provided for @readerSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get readerSettings;

  /// No description provided for @readerSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reading settings'**
  String get readerSettingsTitle;

  /// No description provided for @readerSettingsClose.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get readerSettingsClose;

  /// No description provided for @readerSettingsReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get readerSettingsReset;

  /// No description provided for @readerSettingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get readerSettingsTheme;

  /// No description provided for @readerThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get readerThemeSystem;

  /// No description provided for @readerThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get readerThemeLight;

  /// No description provided for @readerThemeSepia.
  ///
  /// In en, this message translates to:
  /// **'Sepia'**
  String get readerThemeSepia;

  /// No description provided for @readerThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get readerThemeDark;

  /// No description provided for @readerThemeBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get readerThemeBlack;

  /// No description provided for @readerSettingsFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get readerSettingsFont;

  /// No description provided for @readerFontSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get readerFontSystem;

  /// No description provided for @readerSettingsFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get readerSettingsFontSize;

  /// No description provided for @readerSettingsFontSizeDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease font size'**
  String get readerSettingsFontSizeDecrease;

  /// No description provided for @readerSettingsFontSizeIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase font size'**
  String get readerSettingsFontSizeIncrease;

  /// No description provided for @readerSettingsLineHeight.
  ///
  /// In en, this message translates to:
  /// **'Line spacing'**
  String get readerSettingsLineHeight;

  /// No description provided for @readerSettingsLineHeightDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease line spacing'**
  String get readerSettingsLineHeightDecrease;

  /// No description provided for @readerSettingsLineHeightIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase line spacing'**
  String get readerSettingsLineHeightIncrease;

  /// No description provided for @readerSettingsMargins.
  ///
  /// In en, this message translates to:
  /// **'Margins'**
  String get readerSettingsMargins;

  /// No description provided for @readerMarginNarrow.
  ///
  /// In en, this message translates to:
  /// **'Narrow'**
  String get readerMarginNarrow;

  /// No description provided for @readerMarginMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get readerMarginMedium;

  /// No description provided for @readerMarginWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get readerMarginWide;

  /// No description provided for @readerSettingsAlignment.
  ///
  /// In en, this message translates to:
  /// **'Alignment'**
  String get readerSettingsAlignment;

  /// No description provided for @readerAlignJustify.
  ///
  /// In en, this message translates to:
  /// **'Justify'**
  String get readerAlignJustify;

  /// No description provided for @readerAlignLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get readerAlignLeft;

  /// No description provided for @readerSettingsHyphenation.
  ///
  /// In en, this message translates to:
  /// **'Hyphenation'**
  String get readerSettingsHyphenation;

  /// No description provided for @readerSettingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save settings'**
  String get readerSettingsSaveFailed;

  /// No description provided for @readerThemeSample.
  ///
  /// In en, this message translates to:
  /// **'A'**
  String get readerThemeSample;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
