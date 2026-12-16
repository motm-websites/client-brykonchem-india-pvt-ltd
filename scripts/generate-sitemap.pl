#!/usr/bin/env perl
# Regenerates sitemap.xml from the main website pages (the homepage) and
# pseo-sitemap.xml from every HTML page in pseo-pages/ (including pages the
# PSEO tool publishes later), so neither needs a manual edit. PSEO URLs are
# never listed in sitemap.xml. Each page's own <link rel="canonical"> is used as
# its URL. Pages are skipped when they are broken (no <html>/<head>/<title>),
# marked noindex, meta-refresh redirects, forwarding pages (listed in
# pseo-pages/forwards.json or carrying the <!-- pseo-forward --> marker), or
# canonicalise to a different URL (duplicates). URLs are de-duplicated.
# lastmod is the page's JSON-LD dateModified, else its datePublished
# (YYYY-MM-DD). Git dates are never used, so bulk commits (analytics, template
# fixes) do not move it; a page with neither date gets no lastmod.
# Each file is only rewritten when its content actually changes.
#
# When writing into the repo (no out-dir), it first rebuilds the guides hub
# (scripts/build-guides-hub.pl), so the hub is listed with its current date,
# and afterwards regenerates llms.txt (scripts/build-llms.pl).
# Run from the repo root:  perl scripts/generate-sitemap.pl [out-dir]
# out-dir (default: repo root) writes the files elsewhere, e.g. for previews.
use strict;
use warnings;
use File::Find;
use FindBin;

my $SITE     = 'https://brykonchem.in';
my $PSEO_DIR = 'pseo-pages';
my $OUT_DIR  = @ARGV ? $ARGV[0] : '.';
my $OUT      = "$OUT_DIR/sitemap.xml";       # main website pages only
my $PSEO_OUT = "$OUT_DIR/pseo-sitemap.xml";  # PSEO pages only
my $IN_REPO  = !@ARGV;

if ($IN_REPO) {
  system($^X, "$FindBin::Bin/build-guides-hub.pl") == 0
    or die "build-guides-hub.pl failed\n";
}

# Forwarding pages (slug => KEEP slug) are never listed.
my %FORWARD;
if (open my $fj, '<:raw', "$PSEO_DIR/forwards.json") {
  my $j = do { local $/; <$fj> };
  close $fj;
  $FORWARD{$1} = 1 while $j =~ /"([a-z0-9-]+)"\s*:/g;
}

# Homepage first, then PSEO pages in a stable order.
my @files = ('index.html');
if (-d $PSEO_DIR) {
  my @pseo;
  find(
    sub { push @pseo, $File::Find::name if -f $_ && /\.html?$/i },
    $PSEO_DIR
  );
  push @files, sort @pseo;
}

my (%seen, @entries);
for my $file (@files) {
  next unless -f $file;
  open my $in, '<:raw', $file or die "Cannot read $file: $!";
  my $html = do { local $/; <$in> };
  close $in;

  if ($file =~ m{(?:^|/)\Q$PSEO_DIR\E/([^/]+)\.html?$}i && $FORWARD{$1}) {
    warn "SKIP (forward): $file\n";
    next;
  }
  if ($html =~ /<!-- pseo-forward -->/) {
    warn "SKIP (forward marker): $file\n";
    next;
  }

  my ($head) = $html =~ m{<head\b[^>]*>(.*?)</head\s*>}is;
  unless (defined $head && $html =~ /<html\b/i && $head =~ m{<title\b[^>]*>\s*\S}i) {
    warn "SKIP (broken: missing <html>, <head> or <title>): $file\n";
    next;
  }

  my %meta_robots;
  for my $tag ($head =~ m{(<meta\b[^>]*>)}gi) {
    my $name    = attr($tag, 'name')       // '';
    my $equiv   = attr($tag, 'http-equiv') // '';
    my $content = attr($tag, 'content')    // '';
    if ($name =~ /^(robots|googlebot)$/i && $content =~ /\bnoindex\b|\bnone\b/i) {
      $meta_robots{noindex} = 1;
    }
    $meta_robots{refresh} = 1 if $equiv =~ /^refresh$/i;
  }
  if ($meta_robots{noindex}) { warn "SKIP (noindex): $file\n"; next; }
  if ($meta_robots{refresh}) { warn "SKIP (meta refresh redirect): $file\n"; next; }

  # The URL this file is actually served at.
  (my $rel = $file) =~ s{^\./}{};
  # A folder's index.html is served at the folder URL (e.g. /pseo-pages/).
  (my $served = $rel) =~ s{(^|/)index\.html?$}{$1}i;
  my $self_url = "$SITE/" . url_path($served);

  # Prefer the page's own canonical URL when it points at this site.
  my $url = $self_url;
  for my $tag ($head =~ m{(<link\b[^>]*>)}gi) {
    next unless (attr($tag, 'rel') // '') =~ /^canonical$/i;
    my $href = attr($tag, 'href') // '';
    $href =~ s/^\s+|\s+$//g;
    $href = "$SITE$href" if $href =~ m{^/};
    if ($href =~ m{^\Q$SITE\E/}i) {
      $url = $href;
    } else {
      warn "NOTE (ignoring off-site canonical '$href'): $file\n";
    }
    last;
  }

  # A page that canonicalises to another page is a duplicate; that other page
  # gets listed in its own right.
  if (lc($url) ne lc($self_url)) {
    warn "SKIP (canonical points elsewhere: $url): $file\n";
    next;
  }
  next if $seen{lc $url}++;

  push @entries, { loc => $url, lastmod => schema_lastmod($html) };
}

# lastmod comes from the page's own JSON-LD only: dateModified, else
# datePublished. Never the git date.
sub schema_lastmod {
  my ($html) = @_;
  my ($mod) = $html =~ /"dateModified"\s*:\s*"(\d{4}-\d{2}-\d{2})/;
  my ($pub) = $html =~ /"datePublished"\s*:\s*"(\d{4}-\d{2}-\d{2})/;
  return $mod // $pub // '';
}

my $is_pseo = sub { $_[0]{loc} =~ m{^\Q$SITE/$PSEO_DIR/\E}i };
write_sitemap($OUT,      grep { !$is_pseo->($_) } @entries);
write_sitemap($PSEO_OUT, grep {  $is_pseo->($_) } @entries);

if ($IN_REPO) {
  system($^X, "$FindBin::Bin/build-llms.pl") == 0
    or die "build-llms.pl failed\n";
}

sub write_sitemap {
  my ($file, @urls) = @_;
  my $xml = qq{<?xml version="1.0" encoding="UTF-8"?>\n}
          . qq{<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n};
  for my $e (@urls) {
    $xml .= "  <url>\n    <loc>" . xml_escape($e->{loc}) . "</loc>\n";
    $xml .= "    <lastmod>$e->{lastmod}</lastmod>\n" if $e->{lastmod};
    $xml .= "  </url>\n";
  }
  $xml .= "</urlset>\n";

  my $old = '';
  if (open my $fh, '<:raw', $file) { local $/; $old = <$fh>; close $fh; }
  if ($old eq $xml) {
    print "$file already up to date (" . scalar(@urls) . " URLs).\n";
  } else {
    open my $out, '>:raw', $file or die "Cannot write $file: $!";
    print $out $xml;
    close $out;
    print "Wrote $file with " . scalar(@urls) . " URLs.\n";
  }
}

sub attr {
  my ($tag, $name) = @_;
  return $1 // $2 // $3 if $tag =~ m{\s\Q$name\E\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))}i;
  return undef;
}

sub url_path {
  my ($path) = @_;
  $path =~ s{\\}{/}g;
  $path =~ s{([^A-Za-z0-9\-._~/])}{sprintf '%%%02X', ord $1}ge;
  return $path;
}

sub xml_escape {
  my ($s) = @_;
  $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g;
  $s =~ s/"/&quot;/g; $s =~ s/'/&apos;/g;
  return $s;
}
