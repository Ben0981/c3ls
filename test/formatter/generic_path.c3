module app;
import std::collections::list;

list::List{ int } global_list;

struct Holder
{
	list::List{int }field;
}

fn list::List{int} copy(list::List{int} param)
{
	std::collections::list::List{  int} local = param;
	return local;
}

fn void main()
{
	Holder holder;
	list::List{int} items = copy(holder.field);
	items.free();
	global_list.free();
}
