import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/vault.dart';

void main() {
  test('book survives a JSON round trip', () {
    final b = Book(id: 'x', title: 'Sapiens', author: 'Harari', pages: 496, page: 212, status: BookStatus.reading, rating: 4, notes: 'n', noteId: 'note1', started: DateTime(2026, 1, 2));
    final c = Book.fromJson(b.toJson());
    expect(c.title, 'Sapiens');
    expect(c.author, 'Harari');
    expect(c.pages, 496);
    expect(c.page, 212);
    expect(c.status, BookStatus.reading);
    expect(c.rating, 4);
    expect(c.noteId, 'note1');
    expect(c.started, DateTime(2026, 1, 2));
    expect(c.finished, isNull);
  });

  test('progress', () {
    expect(Book(id: 'a', pages: 200, page: 50).progress, .25);
    expect(Book(id: 'b').progress, 0);
    expect(Book(id: 'c', status: BookStatus.finished).progress, 1);
    expect(Book(id: 'd', pages: 100, page: 300).progress, 1);
  });

  test('unknown status or bad rating fall back safely', () {
    final b = Book.fromJson({'id': 'z', 'status': 'lost', 'rating': 9});
    expect(b.status, BookStatus.toRead);
    expect(b.rating, 5);
  });
}
