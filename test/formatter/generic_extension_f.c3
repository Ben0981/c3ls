module foo;
struct Foo <Type>
{
	Type a;
}
struct Baz <.Foo>
{
	Foo f;
	Type b;
}
const SIZE <.Foo> = Type::size;
int a, b <.Foo> @private;
fn Type get(Type t) <.Foo> => t;
alias Ptr <.Foo> = Type*;
macro Type twice(Type t) <.Foo> @local => t + t;

module bar <Type>;
struct Root
{
	Type r;
}

module bar <.Root> @private;
struct Leaf
{
	Root r;
}
