#!/usr/bin/env perl
# Builds the guides hub at pseo-pages/index.html (served as /pseo-pages/) from
# pseo-pages/index.json, and refreshes the "newest guides" list in
# partials/footer.html (between <!-- guides:start --> and <!-- guides:end -->)
# and the homepage "Latest guides" block in index.html (between
# <!-- latest-guides:start --> and <!-- latest-guides:end -->).
#
# Only real guides are listed: the page file must exist and must not be a
# forwarding page (pseo-pages/forwards.json or the <!-- pseo-forward --> marker)
# or noindex. Duplicate index.json entries are listed once. Cards are ordered
# newest first by dateModified, else datePublished.
#
# Files are only rewritten when their content changes, so running this twice
# gives no diff. Run from the repo root:  perl scripts/build-guides-hub.pl
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use JSON::PP ();
use ProcessClean qw(
  $SITE $BRAND $BRAND_LONG $LEGAL $ORG_ID $TEL $TEL_DISP $WA_NUM $PSEO_DIR
  $HUB_URL $HUB_PATH slurp spew load_index load_forwards page_info
  html_escape decode_entities encode_attr url_encode human_date ymd
  ga_snippet pixel_snippet
);

my $FOOTER = 'partials/footer.html';
my $FOOTER_COUNT = 6;

# ---- collect guides
my $fw = load_forwards();
my (%seen, @g);
my @slugs = map { $_->{slug} // '' } @{ load_index() };
for my $slug (@slugs) {
  next if $slug eq '' || $slug eq 'index' || $seen{$slug}++;
  next if exists $fw->{$slug};
  my $file = "$PSEO_DIR/$slug.html";
  next unless -f $file;
  my $i = page_info(slurp($file));
  next if $i->{forward} || $i->{noindex};
  my $title = $i->{h1} ne '' ? $i->{h1} : $i->{title};
  $title =~ s/\s*\|\s*\Q$BRAND\E\s*$//;
  push @g, {
    slug    => $slug,
    url     => "$SITE/$PSEO_DIR/$slug.html",
    href    => "/$PSEO_DIR/$slug.html",
    title   => decode_entities($title),
    desc    => decode_entities($i->{desc}),
    updated => ymd($i->{dateModified} || $i->{datePublished}),
    pub     => ymd($i->{datePublished}),
    published => $i->{datePublished} // '',
  };
}
@g = sort { $b->{updated} cmp $a->{updated} || $b->{pub} cmp $a->{pub} || $a->{title} cmp $b->{title} } @g;
die "No guides found\n" unless @g;

# ---- hub page
my $hub_title = "Cleaning, Hygiene & Water Treatment Guides | $BRAND";
my $hub_desc  = 'Guides on CIP, membrane cleaning, boiler, cooling and effluent water treatment, sanitation and facility cleaning chemicals for industrial plants.';
my $hub_date  = (sort { $b cmp $a } map { $_->{updated} } @g)[0];

my $json = JSON::PP->new->canonical->ascii;
my $itemlist = $json->encode({
  '@context' => 'https://schema.org',
  '@type'    => 'ItemList',
  name       => 'Process cleaning and hygiene guides',
  url        => $HUB_URL,
  numberOfItems => scalar @g,
  itemListElement => [ map { { '@type' => 'ListItem', position => $_ + 1, url => $g[$_]{url}, name => $g[$_]{title} } } 0 .. $#g ],
});
my $crumbs = $json->encode({
  '@context' => 'https://schema.org',
  '@type'    => 'BreadcrumbList',
  itemListElement => [
    { '@type' => 'ListItem', position => 1, name => 'Home',   item => "$SITE/" },
    { '@type' => 'ListItem', position => 2, name => 'Guides', item => $HUB_URL },
  ],
});
my $page = $json->encode({
  '@context' => 'https://schema.org',
  '@type'    => 'CollectionPage',
  name       => 'Cleaning, Hygiene & Water Treatment Guides',
  url        => $HUB_URL,
  description => $hub_desc,
  dateModified => $hub_date,
  publisher  => { '@type' => 'Organization', '@id' => $ORG_ID, name => $BRAND_LONG, url => "$SITE/" },
});
$_ =~ s{</}{<\\/}g for $itemlist, $crumbs, $page;

my $cards = '';
for my $x (@g) {
  my $t = html_escape($x->{title});
  my $d = html_escape($x->{desc});
  my $search = encode_attr(lc "$x->{title} $x->{desc}");
  my $when = $x->{updated} ? qq{<p class="hub-card__date">Updated: <time datetime="$x->{updated}">} . human_date($x->{updated}) . qq{</time></p>} : '';
  $cards .= qq{      <li class="hub-card" data-search="$search">\n}
          . qq{        <a href="$x->{href}"><span class="hub-card__title">$t</span><span class="hub-card__desc">$d</span>$when</a>\n}
          . qq{      </li>\n};
}
my $count = scalar @g;
my $wa = "https://wa.me/$WA_NUM?text=" . url_encode("Hi, I'm enquiring about your process cleaning and water treatment guides");
my $ga = ga_snippet();
my $px = pixel_snippet();
my $ht = html_escape($hub_title);
my $hd = html_escape($hub_desc);

my $html = <<"HTML";
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
$ga
$px
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>$ht</title>
<meta name="description" content="$hd" />
<link rel="canonical" href="$HUB_URL" />
<meta name="robots" content="index, follow" />
<link rel="icon" type="image/png" href="/assets/brykonchem-siteicon-500x500.png" />
<meta property="og:type" content="website" />
<meta property="og:site_name" content="$BRAND_LONG" />
<meta property="og:title" content="$ht" />
<meta property="og:description" content="$hd" />
<meta property="og:url" content="$HUB_URL" />
<meta name="twitter:card" content="summary" />
<meta name="twitter:title" content="$ht" />
<meta name="twitter:description" content="$hd" />
<link rel="preconnect" href="https://fonts.googleapis.com" />
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Manrope:wght\@600;700&amp;family=Inter:wght\@400;500;600&amp;display=swap" />
<script type="application/ld+json">$page</script>
<script type="application/ld+json">$crumbs</script>
<script type="application/ld+json">$itemlist</script>
<style>
:root{--brand-accent:#011f55;--brand-accent-2:#027cfc;--text-primary:#111;--text-secondary:#4a5568;--canvas:#f7f8fa;--line:rgba(1,31,85,.16);--font-display:'Manrope',system-ui,sans-serif;--font-body:'Inter',system-ui,sans-serif}
*,*::before,*::after{box-sizing:border-box}
body{margin:0;font-family:var(--font-body);color:var(--text-primary);background:#fff}
.hub{max-width:1180px;margin:0 auto;padding:7.5rem 1.5rem 4rem}
.hub-crumbs ol{list-style:none;display:flex;flex-wrap:wrap;gap:.4rem;margin:0 0 1.25rem;padding:0;font-size:.875rem;color:var(--text-secondary)}
.hub-crumbs li+li::before{content:"\\203A";margin-right:.4rem}
.hub-crumbs a{color:var(--brand-accent-2);text-decoration:none}
.hub h1{font-family:var(--font-display);font-size:clamp(1.9rem,4vw,2.75rem);line-height:1.15;color:var(--brand-accent);margin:0 0 1rem}
.hub-intro{max-width:760px;font-size:1.1rem;line-height:1.7;color:var(--text-secondary);margin:0 0 1.75rem}
.hub-search{display:flex;flex-wrap:wrap;align-items:center;gap:.75rem 1rem;margin:0 0 1.75rem}
.hub-search label{font-weight:600}
.hub-search input{flex:1 1 280px;max-width:520px;padding:.8rem 1rem;font:inherit;border:1px solid var(--line);border-radius:10px}
.hub-search input:focus{outline:2px solid var(--brand-accent-2);outline-offset:1px}
.hub-count{font-size:.9rem;color:var(--text-secondary)}
.hub-grid{list-style:none;margin:0;padding:0;display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:1rem}
.hub-card a{display:flex;flex-direction:column;gap:.55rem;height:100%;box-sizing:border-box;padding:1.25rem;border:1px solid var(--line);border-radius:12px;text-decoration:none;color:inherit;background:#fff;transition:box-shadow .2s,border-color .2s}
.hub-card a:hover,.hub-card a:focus-visible{border-color:var(--brand-accent-2);box-shadow:0 4px 20px rgba(1,31,85,.1)}
.hub-card__title{font-family:var(--font-display);font-weight:700;font-size:1.08rem;line-height:1.35;color:var(--brand-accent)}
.hub-card__desc{font-size:.95rem;line-height:1.55;color:var(--text-secondary)}
.hub-card__date{margin:auto 0 0;font-size:.8rem;color:var(--text-secondary)}
.hub-empty{display:none;margin:1rem 0;color:var(--text-secondary)}
.hub-cta{margin:3rem 0 0;padding:2rem;border-radius:16px;background:var(--brand-accent);color:#fff}
.hub-cta h2{font-family:var(--font-display);margin:0 0 .5rem;font-size:1.5rem}
.hub-cta p{margin:0 0 1.25rem;line-height:1.6;color:rgba(255,255,255,.85)}
.hub-cta-actions{display:flex;flex-wrap:wrap;gap:.75rem}
.hub-cta-actions a{display:inline-block;padding:.8rem 1.25rem;border-radius:10px;font-weight:600;text-decoration:none}
.hub-btn--primary{background:#fff;color:var(--brand-accent)}
.hub-btn--wa{background:#1a9e52;color:#fff}
.hub-btn--call{border:1px solid rgba(255,255,255,.6);color:#fff}
</style>
</head>
<body>
<main class="hub" id="main">
  <nav class="hub-crumbs" aria-label="Breadcrumb"><ol><li><a href="/">Home</a></li><li aria-current="page">Guides</li></ol></nav>
  <h1>Process cleaning, hygiene &amp; water treatment guides</h1>
  <p class="hub-intro">Practical guides from the $BRAND_LONG team on CIP and membrane cleaning, boiler, cooling tower and effluent water treatment, sanitation and facility cleaning. Each guide is written for plant, process and facility teams choosing or improving a cleaning or water treatment programme.</p>
  <div class="hub-search" role="search">
    <label for="hub-q">Search guides</label>
    <input id="hub-q" type="search" placeholder="Try CIP, boiler, RO, effluent, Pune" autocomplete="off" />
    <span class="hub-count" id="hub-count" aria-live="polite">$count guides</span>
  </div>
  <ul class="hub-grid" id="hub-grid">
$cards  </ul>
  <p class="hub-empty" id="hub-empty">No guides match that search. Try a shorter word, or ask our team directly.</p>
  <section class="hub-cta" aria-labelledby="hub-cta-h">
    <h2 id="hub-cta-h">Talk to the $BRAND team</h2>
    <p>Tell us about your cleaning challenge and we will recommend a chemistry and application approach for your process.</p>
    <div class="hub-cta-actions">
      <a class="hub-btn--primary" href="/#contact-cta">Request a Process Assessment</a>
      <a class="hub-btn--wa" href="$wa" target="_blank" rel="noopener">WhatsApp us</a>
      <a class="hub-btn--call" href="tel:$TEL">Call $TEL_DISP</a>
    </div>
  </section>
</main>
<script>
(function () {
  var q = document.getElementById('hub-q');
  var cards = document.querySelectorAll('#hub-grid .hub-card');
  var count = document.getElementById('hub-count');
  var empty = document.getElementById('hub-empty');
  if (!q) return;
  q.addEventListener('input', function () {
    var words = q.value.toLowerCase().split(/\\s+/).filter(Boolean);
    var shown = 0;
    for (var i = 0; i < cards.length; i++) {
      var text = cards[i].getAttribute('data-search') || '';
      var ok = true;
      for (var j = 0; j < words.length; j++) {
        if (text.indexOf(words[j]) === -1) { ok = false; break; }
      }
      cards[i].style.display = ok ? '' : 'none';
      if (ok) shown++;
    }
    count.textContent = shown + (shown === 1 ? ' guide' : ' guides');
    empty.style.display = shown ? 'none' : 'block';
  });
})();
</script>
</body>
</html>
HTML

my $hub_changed = spew("$PSEO_DIR/index.html", $html);
print $hub_changed ? "Wrote $PSEO_DIR/index.html ($count guides)\n" : "$PSEO_DIR/index.html unchanged ($count guides)\n";

# ---- footer: newest guides by publish date
if (-f $FOOTER) {
  my @newest = (sort { $b->{pub} cmp $a->{pub} || $a->{title} cmp $b->{title} } @g)[0 .. ($FOOTER_COUNT < @g ? $FOOTER_COUNT : scalar @g) - 1];
  my $list = "<!-- guides:start -->\n        <ul role=\"list\">\n"
    . join('', map { '          <li><a href="' . $_->{href} . '">' . html_escape($_->{title}) . "</a></li>\n" } @newest)
    . "        </ul>\n        <!-- guides:end -->";
  my $f = slurp($FOOTER);
  if ($f =~ s{<!-- guides:start -->.*?<!-- guides:end -->}{$list}s) {
    print spew($FOOTER, $f) ? "Updated $FOOTER newest guides\n" : "$FOOTER unchanged\n";
  } else {
    warn "WARN: $FOOTER has no guides:start/guides:end markers\n";
  }
}

# ---- homepage: "Latest guides" block in index.html (between
# <!-- latest-guides:start --> and <!-- latest-guides:end -->), right after the
# "Process cleaning guides" section. The 6 newest guides by datePublished (a tie
# goes to the newer dateModified, then the title), each with its title, the
# meta description cut to 20 words and its Updated date. Plain HTML, no JS.
my $HOME = 'index.html';
my $LATEST_COUNT = 6;
if (-f $HOME) {
  my @latest = (sort { ($b->{published} // '') cmp ($a->{published} // '') || $b->{updated} cmp $a->{updated} || $a->{title} cmp $b->{title} } @g);
  @latest = @latest[0 .. ($LATEST_COUNT < @latest ? $LATEST_COUNT : scalar @latest) - 1];
  my $cut = sub {
    my @w = split ' ', shift // '';
    return join(' ', @w) if @w <= 20;
    my $s = join ' ', @w[0 .. 19];
    $s =~ s/[,;:.\x{2013}\x{2014}-]+$//;
    return "$s\x{2026}";
  };
  my $cards = join '', map {
    '            <li class="home-guide"><a href="' . $_->{href} . '">'
      . '<span class="home-guide__title">' . html_escape($_->{title}) . '</span>'
      . '<span class="home-guide__desc">' . html_escape($cut->($_->{desc})) . '</span>'
      . '<span class="home-guide__date">Updated: <time datetime="' . $_->{updated} . '">' . human_date($_->{updated}) . '</time></span>'
      . "</a></li>\n"
  } @latest;
  my $block = <<"BLOCK";
<!-- latest-guides:start -->
    <section class="section section-anchor" id="latest-guides" aria-labelledby="latest-guides-heading">
      <div class="container">
        <div class="reveal">
          <span class="kicker">New</span>
          <div class="accent-bar"></div>
          <h2 id="latest-guides-heading">Latest guides</h2>
          <ul class="home-guides-grid">
$cards          </ul>
          <p class="home-guides-all"><a href="/pseo-pages/">See all guides &rarr;</a></p>
        </div>
      </div>
    </section>
    <!-- latest-guides:end -->
BLOCK
  chomp $block;
  my $h = slurp($HOME);
  if ($h =~ s{<!-- latest-guides:start -->.*?<!-- latest-guides:end -->}{$block}s) {
    print spew($HOME, $h) ? "Updated $HOME latest guides\n" : "$HOME latest guides unchanged\n";
  } else {
    warn "WARN: $HOME has no latest-guides:start/latest-guides:end markers\n";
  }
}
