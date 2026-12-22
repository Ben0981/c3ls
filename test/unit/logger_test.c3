module lsp::logger_test @test;
import lsp, std::io;

fn void init_opens_the_log_file()
{
	Path log_path = path::temp_directory(tmem)!!.tappend("c3ls_logger_test.log")!!;
	String saved_path = server::log_path;
	server::log_path = (String)log_path;
	defer server::log_path = saved_path;
	defer (void)file::delete((String)log_path);

	PanicFn saved_panic = builtin::panic;
	logger::init();
	// A failing assert needs the test runner's handler back.
	builtin::panic = saved_panic;
	assert(logger::has_log_file);
	(void)io::fprintfn(&logger::log_file, "written through the log file");
	logger::close();

	String text = (String)file::load(tmem, (String)log_path)!!;
	assert(text.contains("written through the log file"), "log file: %s", text);
}

fn void crash_is_written_with_its_backtrace()
{
	Path log_path = path::temp_directory(tmem)!!.tappend("c3ls_logger_crash_test.log")!!;
	String saved_path = server::log_path;
	server::log_path = (String)log_path;
	defer server::log_path = saved_path;
	defer (void)file::delete((String)log_path);
	PanicFn saved_panic = builtin::panic;
	logger::init();
	PanicFn installed = builtin::panic;
	// A failing assert needs the test runner's handler back.
	builtin::panic = saved_panic;
	assert(installed == &logger::log_panic);
	logger::write_crash("boom", "where.c3", "somewhere", 7);
	logger::close();

	String text = (String)file::load(tmem, (String)log_path)!!;
	assert(text.contains("CRASH: boom (where.c3:7 in somewhere)"), "log file: %s", text);
	assert(text.contains("crash_is_written_with_its_backtrace"), "no backtrace: %s", text);
	assert(!text.contains("write_crash"), "logger frames kept: %s", text);
}
