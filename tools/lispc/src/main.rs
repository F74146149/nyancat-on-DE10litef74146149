use ariadne::{Color, Config, IndexType, Label, Report, ReportKind, Source};
use chumsky::error::Rich;
use clap::Parser;
use std::io::Write;
use std::process::ExitCode;
use std::{fs::File, io::BufWriter, path::Path};

fn report_errors<T: std::fmt::Display>(filename: &str, src: &str, errs: &[Rich<'_, T>]) {
    for e in errs {
        let span = e.span().into_range();

        let mut report = Report::build(ReportKind::Error, (filename, span.clone()))
            // 重要：chumsky 的 span 是 byte offset，ariadne 預設算 char index
            .with_config(Config::new().with_index_type(IndexType::Byte))
            .with_message(e.to_string())
            .with_label(
                Label::new((filename, span))
                    .with_message(e.reason().to_string())
                    .with_color(Color::Red),
            );

        // 有用 .labelled().as_context() 的話，順便把 context 印出來
        for (label, ctx_span) in e.contexts() {
            report = report.with_label(
                Label::new((filename, ctx_span.into_range()))
                    .with_message(format!("while parsing this {label}"))
                    .with_color(Color::Yellow),
            );
        }

        report
            .finish()
            .eprint((filename, Source::from(src)))
            .unwrap();
    }
}

#[derive(Parser, Debug)]
#[command(version, about)]
struct Cli {
    #[arg(required = true)]
    file: String,

    #[arg(short, long)]
    output: String,
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let file_path = Path::new(&cli.file);
    let filename = match &file_path.file_name() {
        None => {
            eprintln!("{}: is not a file", cli.file);
            return ExitCode::FAILURE;
        }
        Some(v) => &v.to_string_lossy(),
    };

    let prog_name = file_path.file_prefix().unwrap().to_string_lossy();

    if prog_name
        .chars()
        .any(|c| !c.is_ascii_alphanumeric() && c != '_')
        || prog_name.chars().next().is_some_and(|c| c.is_ascii_digit())
    {
        eprintln!(
            "{}: filename can only start with [a-zA-Z_] and contain [a-zA-Z0-9_]",
            cli.file
        );
        return ExitCode::FAILURE;
    }
    let src = match std::fs::read_to_string(file_path) {
        Err(err) => {
            eprintln!("{}: {err}", cli.file);
            return ExitCode::FAILURE;
        }
        Ok(v) => v,
    };

    match lispc::compile(&prog_name, &src) {
        Ok(asm) => {
            let file = match File::create(&cli.output) {
                Err(err) => {
                    eprintln!("{}: {err}", cli.output);
                    return ExitCode::FAILURE;
                }
                Ok(v) => v,
            };
            let mut output = BufWriter::new(file);
            if let Err(err) = output.write_all(&asm.into_bytes()) {
                eprintln!("{}: {err}", cli.output);
                return ExitCode::FAILURE;
            }
            if let Err(err) = output.flush() {
                eprintln!("{}: {err}", cli.output);
                return ExitCode::FAILURE;
            }
            ExitCode::SUCCESS
        }
        Err(errs) => {
            report_errors(filename, &src, &errs);
            ExitCode::FAILURE
        }
    }
}
