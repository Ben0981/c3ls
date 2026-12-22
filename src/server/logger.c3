module lsp::core::logger;
import lsp::server, std::io, std::time, std::collections::list, std::os::backtrace;

File log_file;
bool has_log_file = false;
LogPriority priority_level;
bool writing_crash;

fn void init()
{
	priority_level = to_category(server::log_level);

	if (server::log_path.len == 0) return;

	if (try opened = file::open(server::log_path, "w"))
	{
		log_file = opened;
		has_log_file = true;
		builtin::panic = &log_panic;
		log::info("Logging to file: %s", server::log_path);
	}
	else
	{
		log::error("Failed to open log file: %s", server::log_path);
	}
}

<*
 Writes a crash to the log file, then lets the default handler report it on stderr.
*>
fn void log_panic(String summary, String file, String function, int line, String fmt, any[] args)
{
	@stack_mem(512; Allocator smem)
	{
		DString message;
		message.init(smem);
		if (fmt.len)
		{
			message.appendf(fmt, ...args);
		}
		else
		{
			message.append(summary);
		}
		write_crash(message.str_view(), file, function, line);
	};
	builtin::default_panic(summary, file, function, line, fmt, args);
}

<*
 Writes the crash `message` at `file`:`line` and the current backtrace to the log file.
 A crash while writing one only reaches stderr.
*>
fn void write_crash(String message, String file, String function, int line)
{
	if (!has_log_file || writing_crash) return;
	writing_crash = true;
	defer writing_crash = false;
	(void)io::fprintfn(&log_file, "CRASH: %s (%s:%d in %s)", message, file, line, function);
	@stack_mem(8192; Allocator smem)
	{
		void*[256] buffer;
		BacktraceList? frames = backtrace::symbolize_backtrace(smem, backtrace::capture_current(&buffer));
		if (try frames)
		{
			sz skipped = builtin::panic_print_backtrace_count(frames, 0);
			foreach (idx, &frame : frames)
			{
				// Its own frames; Windows names them without their module.
				if (idx < skipped || frame.function.ends_with("write_crash") || frame.function.ends_with("log_panic")) continue;
				(void)io::fprintfn(&log_file, "  in %s", *frame);
			}
		}
	};
	(void)log_file.flush();
}

fn void flush()
{
	if (!has_log_file) return;
	(void)log_file.flush();
}

fn void close()
{
	if (!has_log_file) return;
	(void)log_file.close();
	has_log_file = false;
}

struct LspLogger (Logger)
{
	void* dummy;
}

fn LogPriority to_category(LogLevel level) @local
{
	switch (level)
	{
		case DEBUG: return DEBUG;
		case INFO:  return INFO;
		case WARN:  return WARN;
		default:
			return ERROR;
	}
}

fn void LspLogger.log(&self, LogPriority priority, LogCategory category, LogTag tag, String file, String function, int line, String fmt, any[] args) @dynamic
{
	@stack_mem(256 + 64; Allocator mem)
	{
		DString str;
		str.init(mem, 256);
		str.appendf(fmt, ...args);
		TzDateTime time = datetime::now().to_local();

		$if log::FULL_LOG:
			if (has_log_file)
			{
				(void)io::fprintfn(&log_file, "[%02d:%02d:%02d:%04d] %s:%d [%s] %s", time.hour, time.min, time.sec, (time.usec / 1000), file, line, priority, str);
				(void)log_file.flush();
			}
			if (priority < priority_level) return;
			io::eprintfn("[%02d:%02d:%02d:%04d] %s:%d [%s] %s", time.hour, time.min, time.sec, (time.usec / 1000), file, line, priority, str);
		$else
			if (has_log_file)
			{
				(void)io::fprintfn(&log_file, "[%02d:%02d:%02d:%04d] [%s] %s", time.hour, time.min, time.sec, (time.usec / 1000), priority, str);
				(void)log_file.flush();
			}
			if (priority < priority_level) return;
			io::eprintfn("[%02d:%02d:%02d:%04d] [%s] %s", time.hour, time.min, time.sec, (time.usec / 1000), priority, str);
		$endif
	};
}
