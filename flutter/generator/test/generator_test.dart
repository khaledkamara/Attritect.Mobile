import 'package:attritect_generator/attritect_generator.dart';
import 'package:test/test.dart';

String run(String body) => generatePages({'m.dart': body}).code;

Matcher failsWith(String text) => throwsA(isA<GeneratorException>().having((e) => e.message, 'message', contains(text)));

void main() {
  test('enums with their own numbers use them; plain ones use their position', () {
    final code = run('''
enum Level { low(10), high(20); const Level(this.value); final int value; }
enum Size { small, large }
@CrudPage('things') class Thing { int id = 0; @Grid() Level level = Level.low; @Grid() Size? size; }''');
    expect(code, contains(r"LookupItem('${Level.high.value}', 'High')"));
    expect(code, contains(r"LookupItem('${Size.large.index}', 'Large')"));
    expect(code, contains("'size': i.size?.index"));
  });

  test('a stored choice that the enum no longer has never stops a page', () {
    final code = run('enum S { a, b } @CrudPage(\'t\') class T { int id = 0; @Grid() S s = S.a; @Grid() S? n; }');
    expect(code, isNot(contains('firstWhere')));
  });

  test('ids become names and titles; quotes are escaped', () {
    final code = run('''@CrudPage('user-roles', group: "Bob's") class UserRole { int id = 0; @Grid() @Field() String firstName = ''; }''');
    expect(code, allOf(contains('final userRolesPage = CrudPageDef<UserRole>'), contains("title: 'User roles'"), contains("label: 'First name'"), contains(r"group: 'Bob\'s'")));
  });

  test('row actions, their bools and soft delete', () {
    final code = run('''@CrudPage('a', delete: DeleteMode.soft) @RowAction('pay-now', enabledBy: 'open') @RowAction('go', label: 'Go', navigate: '/b?f.aId={id}')
class A { int id = 0; @Grid() int x = 0; bool get open => x == 0; bool get canEdit => true; }''');
    expect(code, allOf(contains("RowActionSchema('pay-now', label: 'Pay now', enabledBy: 'open')"), contains("navigate: '/b?f.aId={id}'")));
    expect(code, allOf(contains("RowActionSchema('edit', enabledBy: 'canEdit')"), contains("'open': (i) => i.open"), contains('restore: true')));
    expect(() => run("@CrudPage('a') @RowAction('p', enabledBy: 'x') class A { int id = 0; @Grid() int x = 0; }"), failsWith('"x" is not a bool'));
    expect(() => run("@CrudPage('a') @RowAction('p', navigate: '/b/{y}') class A { int id = 0; @Grid() int x = 0; }"), failsWith('"y" is not a property'));
    expect(() => run("@CrudPage('a') @RowAction('edit') class A { int id = 0; @Grid() int x = 0; }"), failsWith('already used'));
  });

  test('comments with @CrudPage in them are not pages', () {
    expect(generatePages({'a.dart': '/// Like @CrudPage.\nclass A {}'}).pages, 0);
  });

  test('mistakes name the file, line and fix', () {
    expect(() => run("@CrudPage('a') class A {\n int id = 0;\n @Grid() List<int> tags = []; }"), failsWith('lib/m.dart:3: tags: type List<int>'));
    expect(() => run("@CrudPage('a') class A { int id = 0; @Grid() late String name; }"), failsWith('not final or late'));
    expect(() => run("@CrudPage('a') class A { @Grid() String name = ''; }"), failsWith('needs a property named id'));
    expect(() => run("@CrudPage('a') class A { int id = 0; @Grid() @Lookup(B) int b = 0; }"), failsWith('B has no @CrudPage'));
    expect(() => run("@CrudPage('a', defaultSort: 'nme') class A { int id = 0; @Grid() String name = ''; }"), failsWith('defaultSort "nme"'));
    expect(() => run("@CrudPage('a') class A { int id = 0; @Grid() int x = 0; } @CrudPage('a') class B { int id = 0; @Grid() int x = 0; }"), failsWith('already declared by A'));
  });
}
