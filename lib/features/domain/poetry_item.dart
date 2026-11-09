class PoetryItem {
  const PoetryItem({
    required this.id,
    required this.title,
    required this.author,
    required this.dynasty,
    required this.form,
    required this.style,
    required this.theme,
    required this.emotion,
    required this.content,
    required this.shuffleKey,
    required this.sequence,
    required this.searchText,
    required this.sourceId,
    this.notes = '',
    this.translation = '',
    this.appreciation = '',
  });

  final String id;
  final String title;
  final String author;
  final String dynasty;
  final String form;
  final String style;
  final String theme;
  final String emotion;
  final String content;
  final int shuffleKey;
  final int sequence;
  final String searchText;
  final String sourceId;
  final String notes;
  final String translation;
  final String appreciation;
}
