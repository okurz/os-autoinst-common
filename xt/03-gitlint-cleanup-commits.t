#!/usr/bin/env perl
# Copyright 2026 SUSE LLC
# SPDX-License-Identifier: GPL-2.0-or-later

use Test::Most;
use Test::Warnings;
use FindBin '$Bin';
use File::Spec;
use File::Temp qw(tempdir);

my $root = File::Spec->rel2abs("$Bin/..");
my @cleanup_options = qw(general.ignore-fixup-commits general.ignore-squash-commits general.ignore-fixup-amend-commits);

sub _slurp {
    my ($path) = @_;
    open my $fh, '<', $path or die "Cannot read $path: $!";
    local $/;
    my $content = <$fh>;
    close $fh;
    return $content;
}

sub _recipe {
    my ($makefile, $target) = @_;
    my ($recipe) = $makefile =~ /^\Q$target\E:[^\n]*\n((?:\t[^\n]*\n|\t\n)*)/m;
    return $recipe // '';
}

my $workflow = _slurp("$root/.github/workflows/base-commit-message-checker.yml");
my $makefile = _slurp("$root/Makefile");
my $gitlint_config = _slurp("$root/.gitlint");
my $pre_commit = _slurp("$root/.pre-commit-config.yaml");

like $gitlint_config, qr/^contrib\s*=.*contrib-disallow-cleanup-commits/m,
  '.gitlint enables the cleanup commit rule';
unlike $gitlint_config, qr/^ignore-(?:fixup|squash|fixup-amend)-commits/m,
  '.gitlint does not skip cleanup commits, which `git commit --fixup` relies on';
unlike $pre_commit, qr/^\s+args:/m, '.pre-commit hook passes no gitlint options of its own';

for my $option (@cleanup_options) {
    my $flag = qr/-c[=\s]+\Q$option\E=false/;
    is scalar(() = $workflow =~ /$flag/g), 1, "shared workflow passes -c $option=false once";
    is scalar(() = _recipe($makefile, 'test-gitlint') =~ /$flag/g), 1, "test-gitlint passes -c $option=false once";
}

SKIP: {
    skip 'gitlint not installed', 7 if system 'which gitlint >/dev/null 2>&1';

    my $dir = tempdir(CLEANUP => 1);
    chdir $dir or die "Cannot enter $dir: $!";
    my @git = (git => '-c', 'user.email=test@example.com', '-c', 'user.name=Test', '-c', 'commit.gpgsign=false');
    ok system(@git, 'init', '-b', 'main') == 0, 'scratch repository created' or BAIL_OUT 'Cannot create scratch repository';
    ok system(@git, 'commit', '--allow-empty', '-m', 'feat: add something') == 0, 'base commit created';
    ok system(@git, 'commit', '--allow-empty', '-m', 'fixup! feat: add something') == 0, 'cleanup commit created';

    my $flags = join ' ', map { "-c $_=false" } @cleanup_options;
    my $range = '--commits HEAD~1..HEAD';
    my $lint = "gitlint --config '$root/.gitlint' $range";

    my $hook_output = qx{$lint 2>&1};
    is $? >> 8, 0, 'commit-msg hook path still accepts a cleanup commit';
    is $hook_output, '', 'nothing reported without the ignore options';

    my $range_output = qx{$lint $flags 2>&1};
    isnt $? >> 8, 0, 'commit message check rejects a cleanup commit';
    like $range_output, qr/CC2 Fixup commits are not allowed/, 'CC2 reported for the cleanup commit';
}

done_testing;
