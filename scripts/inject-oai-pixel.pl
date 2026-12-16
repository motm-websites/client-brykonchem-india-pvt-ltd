#!/usr/bin/env perl
# Injects the OpenAI Ads Measurement Pixel into every HTML page in the site
# that does not already contain it, right after the GA4 gtag block (or, if a
# page has no GA4 block, where inject-ga.pl would put it). Idempotent: pages
# that already contain this Pixel ID are left untouched, so it is safe to run
# on every push. Run from the repo root (after inject-ga.pl):
#   perl scripts/inject-oai-pixel.pl
use strict;
use warnings;
use File::Find;

my $PIXEL_ID = 'Y5D7BkjPDosHaz8LyWWRjm';

# Exact snippet as supplied by the site owner — do not edit.
my $snippet = q{<script>!function(w,d,s,u){if(w.oaiq)return;var q=function(){q.q.push(arguments)};q.q=[];w.oaiq=q;var j=d.createElement(s);j.async=1;j.src=u;var f=d.getElementsByTagName(s)[0];f.parentNode.insertBefore(j,f);}(window,document,"script","https://bzrcdn.openai.com/sdk/oaiq.min.js");oaiq("init",{pixelId:"Y5D7BkjPDosHaz8LyWWRjm",debug:false});</script>};

my @files;
find(
  {
    wanted => sub {
      if (-d $_ && /^(\.git|\.github|node_modules)$/) { $File::Find::prune = 1; return; }
      push @files, $File::Find::name if -f $_ && /\.html?$/i;
    },
    no_chdir => 0,
  },
  '.'
);

my $changed = 0;
for my $file (sort @files) {
  open my $in, '<:raw', $file or die "Cannot read $file: $!";
  my $html = do { local $/; <$in> };
  close $in;

  next if $html =~ /\Q$PIXEL_ID\E/;

  my $eol   = $html =~ /\r\n/ ? "\r\n" : "\n";
  my $block = $eol . '<!-- OpenAI Pixel -->' . $eol . $snippet;

  my ($head) = $html =~ m{(<head\b[^>]*>.*?</head\s*>)}is;
  unless (defined $head) {
    warn "SKIP (no <head>): $file\n";
    next;
  }
  my $new_head = $head;
  # Replacement side uses a sub-expression so the snippet's $ and @ are never interpolated.
  $new_head =~ s{(gtag\(\s*'config'.*?</script>)}{$1 . $block}ies
    or $new_head =~ s{(<meta\s[^>]*charset\s*=[^>]*>)}{$1 . $block}ie
    or $new_head =~ s{(<head\b[^>]*>)}{$1 . $block}ie;

  substr($html, index($html, $head), length $head) = $new_head;

  open my $out, '>:raw', $file or die "Cannot write $file: $!";
  print $out $html;
  close $out;
  print "Injected OpenAI Pixel into $file\n";
  $changed++;
}

print "Done: $changed file(s) updated.\n";
