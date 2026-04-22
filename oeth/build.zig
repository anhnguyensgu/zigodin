const std = @import("std");

pub fn build(b: *std.Build) void {
    const odin_exe = b.option([]const u8, "odin", "Path to the odin executable") orelse "odin";
    const git_exe = b.option([]const u8, "git", "Path to the git executable") orelse "git";
    const dep_url = b.option([]const u8, "dep-url", "Git URL for the odin-http dependency") orelse "https://github.com/laytan/odin-http.git";
    const dep_branch = b.option([]const u8, "dep-branch", "Git branch to clone for odin-http") orelse "main";
    const dep_rev = b.option([]const u8, "dep-rev", "Optional commit to check out after cloning odin-http") orelse "112c49b5bcee31308a695cc3f05d156d314a61a6";

    const clone_dep = b.addSystemCommand(&.{
        git_exe,
        "-c",
        "advice.detachedHead=false",
        "clone",
        "--quiet",
        "--branch",
        dep_branch,
        dep_url,
    });
    const dep_checkout = clone_dep.addOutputDirectoryArg("odin-http");

    const checkout_dep = b.addSystemCommand(&.{ git_exe, "-C" });
    checkout_dep.addDirectoryArg(dep_checkout);
    checkout_dep.addArgs(&.{ "checkout", "--quiet", dep_rev });
    checkout_dep.step.dependOn(&clone_dep.step);

    const install_dep = b.addInstallDirectory(.{
        .source_dir = dep_checkout,
        .install_dir = .prefix,
        .install_subdir = "deps/odin-http",
    });
    install_dep.step.dependOn(&checkout_dep.step);
    b.getInstallStep().dependOn(&install_dep.step);

    const build_app = b.addSystemCommand(&.{ odin_exe, "build" });
    build_app.setCwd(b.path("."));
    build_app.step.dependOn(&install_dep.step);
    build_app.addDirectoryArg(b.path("app"));
    build_app.addArg(b.fmt("-collection:deps={s}", .{b.getInstallPath(.prefix, "deps")}));
    const app_bin = build_app.addPrefixedOutputFileArg("-out:", "zig-odin-http-poc");

    const install_bin = b.addInstallBinFile(app_bin, "zig-odin-http-poc");
    b.getInstallStep().dependOn(&install_bin.step);

    const run_app = b.addSystemCommand(&.{"env"});
    run_app.addFileArg(app_bin);
    run_app.stdio = .inherit;

    const build_step = b.step("app", "Build the Odin app using the fetched odin-http dependency");
    build_step.dependOn(&build_app.step);

    const run_step = b.step("run", "Run the Odin app built through Zig");
    run_step.dependOn(&run_app.step);
}
