package ProcessClean;
# Shared helpers for the site's Perl scripts (guard-pseo.pl, fix-pseo-pages.pl,
# build-guides-hub.pl, generate-sitemap.pl). Core Perl only, so GitHub runners
# need nothing installed. HTML is handled as decoded text (UTF-8 in, UTF-8 out).
use strict;
use warnings;
use Encode qw(decode encode);
use JSON::PP ();
use Exporter 'import';

our @EXPORT_OK = qw(
  $SITE $BRAND $BRAND_LONG $LEGAL $ORG_ID $GA_ID $PIXEL_ID
  $TEL $TEL_DISP $WA_NUM $WA_DISP $EMAIL $PSEO_DIR $HUB_URL $HUB_PATH
  slurp spew json_decode json_encode load_forwards save_forwards
  load_index save_index real_slugs page_info brand_title strip_tags
  decode_entities encode_attr html_escape url_encode trim today
  human_date ymd forward_page is_forward ga_snippet pixel_snippet
  out_of_scope_topic primary_keyword
);

our $SITE       = 'https://brykonchem.in';
our $BRAND      = 'ProcessClean';
our $BRAND_LONG = 'ProcessClean by Brykonchem';
our $LEGAL      = 'Brykonchem India Pvt. Ltd.';
our $ORG_ID     = "$SITE/#organization";
our $GA_ID      = 'G-K9FP6YZ4YM';
our $PIXEL_ID   = 'Y5D7BkjPDosHaz8LyWWRjm';
our $TEL        = '+919975245369';
our $TEL_DISP   = '+91 99752 45369';
our $WA_NUM     = '918600137420';
our $WA_DISP    = '+91 86001 37420';
our $EMAIL      = 'devbratp@brykonchem.com';
our $PSEO_DIR   = 'pseo-pages';
our $HUB_PATH   = '/pseo-pages/';
our $HUB_URL    = "$SITE/pseo-pages/";

# ---------------------------------------------------------------- file I/O
sub slurp {
  my ($f) = @_;
  open my $in, '<:raw', $f or die "Cannot read $f: $!";
  local $/;
  my $c = <$in>;
  close $in;
  return decode('UTF-8', $c);
}

# Writes only when the content changed; returns 1 if the file was written.
sub spew {
  my ($f, $c) = @_;
  my $bytes = encode('UTF-8', $c);
  if (-f $f) {
    open my $in, '<:raw', $f or die "Cannot read $f: $!";
    local $/;
    my $old = <$in>;
    close $in;
    return 0 if defined $old && $old eq $bytes;
  }
  open my $out, '>:raw', $f or die "Cannot write $f: $!";
  print $out $bytes;
  close $out;
  return 1;
}

sub json_decode { JSON::PP->new->relaxed->decode($_[0]) }
sub json_encode { JSON::PP->new->canonical->pretty->indent_length(2)->encode($_[0]) }

# ------------------------------------------------------------ data files
# forwards.json: { "duplicate-slug": "keep-slug" }  ("" = the guides hub)
sub load_forwards {
  my $f = "$PSEO_DIR/forwards.json";
  return {} unless -f $f;
  return json_decode(slurp($f));
}
sub save_forwards {
  my ($h) = @_;
  return spew("$PSEO_DIR/forwards.json", json_encode($h));
}

sub load_index {
  my $f = "$PSEO_DIR/index.json";
  return [] unless -f $f;
  my $d = json_decode(slurp($f));
  return ref $d eq 'ARRAY' ? $d : [];
}
sub save_index {
  my ($a) = @_;
  # Same layout the publishing tool writes: 2-space indent, keys in its order.
  my @order = qw(slug path title keyword publishedAt);
  my @out;
  for my $e (@$a) {
    my @kv;
    my %seen;
    for my $k (@order, sort keys %$e) {
      next if $seen{$k}++ || !exists $e->{$k};
      push @kv, '    ' . JSON::PP->new->encode($k) . ': ' . JSON::PP->new->allow_nonref->encode($e->{$k});
    }
    push @out, "  {\n" . join(",\n", @kv) . "\n  }";
  }
  return spew("$PSEO_DIR/index.json", "[\n" . join(",\n", @out) . "\n]\n");
}

# Every pSEO page file that is a real (not forwarding) page, sorted.
sub real_slugs {
  opendir my $dh, $PSEO_DIR or die "Cannot open $PSEO_DIR: $!";
  my @s = sort map { /^(.+)\.html$/ ? $1 : () } grep { $_ ne 'index.html' } readdir $dh;
  closedir $dh;
  my $fw = load_forwards();
  return grep { !exists $fw->{$_} && !is_forward(slurp("$PSEO_DIR/$_.html")) } @s;
}

sub is_forward { return $_[0] =~ /<!-- pseo-forward -->/ ? 1 : 0 }

# ------------------------------------------------------------ page parsing
sub page_info {
  my ($html) = @_;
  my %i;
  my ($head) = $html =~ m{<head\b[^>]*>(.*?)</head>}is;
  $head //= '';
  ($i{title}) = $head =~ m{<title>(.*?)</title>}is;
  ($i{desc})  = $head =~ m{<meta\s+name="description"\s+content="([^"]*)"}i;
  ($i{canonical}) = $head =~ m{<link\s+rel="canonical"\s+href="([^"]+)"}i;
  my ($h1) = $html =~ m{<body\b.*?<h1\b[^>]*>(.*?)</h1>}is;
  $i{h1} = defined $h1 ? trim(strip_tags($h1)) : '';
  for my $k (qw(datePublished dateModified)) {
    ($i{$k}) = $html =~ /"$k"\s*:\s*"([^"]+)"/;
  }
  $i{noindex} = $head =~ m{<meta\s+name="robots"\s+content="[^"]*noindex}i ? 1 : 0;
  $i{forward} = is_forward($html);
  $_ = defined $_ ? trim($_) : '' for @i{qw(title desc canonical)};
  return \%i;
}

# "<page title> | ProcessClean", at most 60 characters (entities counted as
# one character). Existing brand suffixes and a trailing "?" are dropped; a
# title that is too long is shortened at a colon, then word by word.
sub brand_title {
  my ($t, $max) = @_;
  $max ||= 60;
  my $suffix = " | $BRAND";
  $t = trim($t // '');
  $t =~ s/\s*[|\x{2013}\x{2014}-]\s*(?:ProcessClean|Brykonchem)\b.*$//i;
  $t =~ s/\s*\?\s*$//;
  $t =~ s/\s+/ /g;
  my $len = sub { length(decode_entities($_[0])) };
  my $limit = $max - length($suffix);
  if ($len->($t) > $limit && $t =~ /^(.{12,}?):\s/) {
    $t = $1;
  }
  while ($len->($t) > $limit) {
    $t =~ s/\s+\S+$// or last;
    $t =~ s/[\s,;:&-]+$//;
    $t =~ s/\s+(?:and|or|for|in|of|the|to|with|a|an|&amp;)$//i;
  }
  return $t . $suffix;
}

# The words that make up a page's search target: title or H1 without brand,
# lower case, stop words and plural "s" dropped.
sub primary_keyword {
  my ($s) = @_;
  $s = lc decode_entities(strip_tags($s // ''));
  $s =~ s/\s*\|.*$//;
  $s =~ s/[^a-z0-9]+/ /g;
  my %stop = map { $_ => 1 } qw(a an the in for of and to with by your how what which are is do does on near best top guide);
  my @w = map { s/s$//r } grep { !$stop{$_} && length } split ' ', $s;
  return join ' ', @w;
}

# Topics the business does not sell: a new page whose title or H1 matches one
# is forwarded to the guides hub. Empty, because the water-treatment, effluent
# and conveyor ranges (BRYKON, MEMSAFE, DRYSLIDE) are listed on brykonchem.com.
# Add a qr// here only for a topic confirmed as not supplied.
our @OUT_OF_SCOPE = ();

# The out-of-scope topic a page is about, or ''.
sub out_of_scope_topic {
  my ($text) = @_;
  $text = lc decode_entities($text // '');
  for my $re (@OUT_OF_SCOPE) {
    return $& if $text =~ $re;
  }
  return '';
}

# ------------------------------------------------------------ text helpers
sub strip_tags { my $s = shift // ''; $s =~ s/<[^>]*>//g; $s =~ s/\s+/ /g; $s }
sub trim       { my $s = shift // ''; $s =~ s/^\s+|\s+$//g; $s }
sub decode_entities {
  my $s = shift // '';
  $s =~ s/&nbsp;/ /g;
  $s =~ s/&quot;/"/g; $s =~ s/&#0?39;|&apos;/'/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g;
  $s =~ s/&#(\d+);/chr($1)/ge; $s =~ s/&#x([0-9a-f]+);/chr(hex $1)/gie;
  $s =~ s/&amp;/&/g;
  return $s;
}
sub html_escape {
  my $s = shift // '';
  $s =~ s/&(?!(?:[a-z]+|#\d+|#x[0-9a-f]+);)/&amp;/gi;
  $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; $s =~ s/"/&quot;/g;
  return $s;
}
sub encode_attr { my $s = shift // ''; $s =~ s/"/&quot;/g; $s }
sub url_encode {
  my $s = encode('UTF-8', shift // '');
  $s =~ s/([^A-Za-z0-9\-._~])/sprintf '%%%02X', ord $1/ge;
  return $s;
}

# Today's date (YYYY-MM-DD, UTC); PC_TODAY overrides it for reproducible runs.
sub today {
  return $ENV{PC_TODAY} if ($ENV{PC_TODAY} // '') =~ /^\d{4}-\d{2}-\d{2}$/;
  my @t = gmtime;
  return sprintf '%04d-%02d-%02d', $t[5] + 1900, $t[4] + 1, $t[3];
}
sub ymd { my $d = shift // ''; return $d =~ /^(\d{4}-\d{2}-\d{2})/ ? $1 : '' }
sub human_date {
  my $d = ymd(shift);
  return '' unless $d;
  my ($y, $m, $dd) = split /-/, $d;
  my @mon = qw(January February March April May June July August September October November December);
  return sprintf '%d %s %d', $dd, $mon[$m - 1], $y;
}

# ------------------------------------------------------------ snippets
sub ga_snippet {
  return join "\n",
    '<!-- Google tag (gtag.js) -->',
    qq{<script async src="https://www.googletagmanager.com/gtag/js?id=$GA_ID"></script>},
    '<script>',
    '  window.dataLayer = window.dataLayer || [];',
    '  function gtag(){dataLayer.push(arguments);}',
    q{  gtag('js', new Date());},
    '',
    qq{  gtag('config', '$GA_ID');},
    '</script>';
}
sub pixel_snippet {
  return '<!-- OpenAI Pixel -->' . "\n"
    . q~<script>!function(w,d,s,u){if(w.oaiq)return;var q=function(){q.q.push(arguments)};q.q=[];w.oaiq=q;var j=d.createElement(s);j.async=1;j.src=u;var f=d.getElementsByTagName(s)[0];f.parentNode.insertBefore(j,f);}(window,document,"script","https://bzrcdn.openai.com/sdk/oaiq.min.js");oaiq("init",{pixelId:"~
    . $PIXEL_ID . q~",debug:false});</script>~;
}

# Minimal page that forwards a retired duplicate to the page that now owns its
# search (or to the guides hub). noindex + canonical + meta refresh; the
# <!-- pseo-forward --> marker is what the scripts look for.
sub forward_page {
  my ($keep_slug, $keep_title) = @_;
  my $url   = $keep_slug ? "$SITE/$PSEO_DIR/$keep_slug.html" : $HUB_URL;
  my $href  = $keep_slug ? "/$PSEO_DIR/$keep_slug.html" : $HUB_PATH;
  my $title = html_escape(decode_entities($keep_title || 'Process cleaning & hygiene guides'));
  return <<"HTML";
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
@{[ ga_snippet() ]}
@{[ pixel_snippet() ]}
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>This guide has moved | $BRAND</title>
<meta name="robots" content="noindex, follow" />
<link rel="canonical" href="$url" />
<meta http-equiv="refresh" content="0; url=$url" />
<link rel="icon" type="image/png" href="/assets/brykonchem-siteicon-500x500.png" />
<!-- pseo-forward -->
<style>body{margin:0;font-family:Inter,system-ui,sans-serif;color:#1e293b}.pc-moved{max-width:720px;margin:0 auto;padding:9rem 1.5rem 4rem;font-size:1.125rem;line-height:1.7}.pc-moved a{color:#011f55}</style>
</head>
<body>
<main class="pc-moved">
<p>This guide has moved: <a href="$href">$title</a></p>
</main>
</body>
</html>
HTML
}

1;
