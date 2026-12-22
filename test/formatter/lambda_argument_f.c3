module app;
import libc;

struct Box <Type>
{
	Type value;
}

fn void ignore_sigpipe() @init(1001) @feat(!WIN32)
{
	libc::signal(libc::SIGPIPE, fn void(CInt) {});
}

fn void call(int a, int b) {}

fn void main()
{
	call(1, 2);
	libc::signal(libc::SIGPIPE, fn void(CInt sig)
	{
		call(sig, 2);
	});
	Box{int} box = (Box{int}){ 1 };
	call(box.value, 2);
}