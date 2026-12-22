module app;
import std::collections::list, std::collections::map;

fn void main()
{
	List
	{
		int
	}
	items;
	list::List{
	int} other;
	items.free();
	other.free();
	nested();
}

macro void nested()
{
	HashMap{String,
		List{int}} table;
	table.free();
}
