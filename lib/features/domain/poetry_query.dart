enum PoetryOrder { random, ascending, descending }

class PoetryQuery {
  const PoetryQuery({
    this.text = '',
    this.author = '',
    this.exactAuthor = false,
    this.dynasty = '',
    this.form = '',
    this.style = '',
    this.theme = '',
    this.emotion = '',
    this.translatedOnly = false,
    this.order = PoetryOrder.random,
  });

  final String text;
  final String author;
  final bool exactAuthor;
  final String dynasty;
  final String form;
  final String style;
  final String theme;
  final String emotion;
  final bool translatedOnly;
  final PoetryOrder order;

  bool get hasFilters =>
      text.isNotEmpty ||
      author.isNotEmpty ||
      dynasty.isNotEmpty ||
      form.isNotEmpty ||
      style.isNotEmpty ||
      theme.isNotEmpty ||
      emotion.isNotEmpty ||
      translatedOnly;
}
