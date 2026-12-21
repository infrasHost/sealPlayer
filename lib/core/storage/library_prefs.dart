import 'pref.dart';

final prefStartPage = Pref('startPage', 'home');
final prefRememberTab = Pref('library.rememberTab', false);
final prefHideLibraries = Pref('home.hideLibraries', false);
final prefHideResume = Pref('home.hideResume', false);
final prefHideHero = Pref('home.hideHero', false);
final prefDetailLogo = Pref('detail.logo', true);
final prefSeriesArtwork = Pref('detail.seriesArtwork', false);
final prefDetailChapters = Pref('detail.chapters', true);
final prefShowRating = Pref('poster.rating', false);
final prefHideCount = Pref('poster.hideCount', false);
final prefImageQuality = Pref('image.quality', 'high');
final prefSearchSpecs = Pref('search.specs', false);
final prefSearchHistory = Pref('search.remember', false);
final prefCacheData = Pref('cache.data', true);
final prefCacheDays = Pref('cache.days', 7);
final prefImageDays = Pref('cache.imageDays', 30);
