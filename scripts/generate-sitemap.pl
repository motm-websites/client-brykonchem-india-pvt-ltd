#!/usr/bin/env perl
# Regenerates sitemap.xml from the main website pages (the homepage) and
# pseo-sitemap.xml from every HTML page in pseo-pages/ (including pages the
# PSEO tool publishes later), so neither needs a manual edit. PSEO URLs are
# never listed in sitemap.xml. Each page's own <link rel="canonical"> is used as
# its URL. Pages are skipped when they are broken (no <html>/<head>/<title>),
# marked noindex, meta-refresh redirects, or canonicalise to a different URL
# (duplicates). URLs are de-duplicated. lastmod is the later of the page's JSON-LD
# datePublished/dateModified, else its last git commit
# date. Each file is only rewritten when its content actually changes.
# Run from the repo root:  perl scripts/generate-sitemap.pl [out-dir]
# out-dir (default: repo root) writes the files elsewhere, e.g. for previews.
use strict;
use warnings;
use File::Find;

my $SITE     = 'https://brykonchem.in';
my $PSEO_DIR = 'pseo-pages';
my $OUT_DIR  = @ARGV ? $ARGV[0] : '.';
my $OUT      = "$OUT_DIR/sitemap.xml";       # main website pages only
my $PSEO_OUT = "$OUT_DIR/pseo-sitemap.xml";  # PSEO pages only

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
  my $self_url = $rel eq 'index.html' ? "$SITE/" : "$SITE/" . url_path($rel);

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

  push @entries, { loc => $url, lastmod => schema_lastmod($html) || lastmod($rel) };
}

# PSEO pages carry their real dates in Article JSON-LD. Git dates get bumped by
# bulk commits (GA injection, fixes), so prefer the later of datePublished /
# dateModified from the schema; fall back to git only when neither exists.
sub schema_lastmod {
  my ($html) = @_;
  my ($pub) = $html =~ /"datePublished"\s*:\s*"(\d{4}-\d{2}-\d{2})/;
  my ($mod) = $html =~ /"dateModified"\s*:\s*"(\d{4}-\d{2}-\d{2})/;
  return (sort grep { defined } $pub, $mod)[-1];
}

my $is_pseo = sub { $_[0]{loc} =~ m{^\Q$SITE/$PSEO_DIR/\E}i };
write_sitemap($OUT,      grep { !$is_pseo->($_) } @entries);
write_sitemap($PSEO_OUT, grep {  $is_pseo->($_) } @entries);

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

# Date (YYYY-MM-DD) of the last commit touching the file; falls back to the
# file's modification time for uncommitted pages.
sub lastmod {
  my ($file) = @_;
  my $date = `git log -1 --format=%cs -- "$file" 2>/dev/null` // '';
  chomp $date;
  return $date if $date =~ /^\d{4}-\d{2}-\d{2}$/;
  my $mtime = (stat $file)[9] or return '';
  my @t = gmtime $mtime;
  return sprintf '%04d-%02d-%02d', $t[5] + 1900, $t[4] + 1, $t[3];
}

sub xml_escape {
  my ($s) = @_;
  $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g;
  $s =~ s/"/&quot;/g; $s =~ s/'/&apos;/g;
  return $s;
}
