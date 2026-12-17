package Products;
# ProcessClean product catalogue, as listed on brykonchem.com (16 Dec 2026):
# product names, what each is for (brykonchem.com's own wording, shortened;
# no performance figures) and the brykonchem.com page of its family.
# fix-pseo-pages.pl ("products" feature) uses it to build the "Related
# ProcessClean products" box on each guide; the site checks use it to make sure
# no product name appears that is not in this list.
# Only add a product here once it is listed on brykonchem.com.
use strict;
use warnings;
use utf8;
use Exporter 'import';
our @EXPORT_OK = qw(%GROUP %PRODUCT @BRANDS products_for topic_products);

my $C = 'https://brykonchem.com/cip-chemicals';
# group => [label shown in the box (brand word first), brykonchem.com page]
our %GROUP = (
  alkaline => ['ABLUTE alkaline cleaning',              "$C/alkaline-cleaning/"],
  acid     => ['ABLUTE acid cleaning &amp; descaling',  "$C/acid-cleaning-descaling/"],
  foam     => ['ABLUTE foam &amp; open-plant cleaning', "$C/foam-open-plant-cleaning/"],
  heavy    => ['ABLUTE heavy-duty cleaning',            "$C/heavy-duty-specialized-cleaning/"],
  multi    => ['ABLUTE surface &amp; multipurpose cleaning', "$C/general-surface-multipurpose-cleaning/"],
  sanitise => ['ABLUTE sanitisation &amp; disinfection', "$C/sanitization-disinfection/"],
  boost    => ['ABLUTE cleaning performance enhancers', "$C/cleaning-performance-enhancement/"],
  support  => ['ABLUTE hand hygiene and DRYSLIDE conveyor support', "$C/hygiene-process-support/"],
  membrane => ['MemSafe membrane performance',           'https://brykonchem.com/membrane-performance-solutions/'],
  ro       => ['MEMSAFE RO membrane treatment &amp; care', 'https://brykonchem.com/ro-membrane-treatment-care-solutions/'],
  boiler   => ['BRYKON boiler water treatment',          'https://brykonchem.com/boiler-water-treatment-solutions/'],
  cooling  => ['BRYKON cooling water treatment',         'https://brykonchem.com/cooling-water-performance-solutions/'],
  effluent => ['BRYKON effluent &amp; wastewater treatment', 'https://brykonchem.com/effluent-wastewater-treatment-solutions/'],
  hygiene  => ['BRYKLEEN products, PRISTINEPRO range',          'https://brykonchem.com/hygiene-sanitation-solutions/'],
);

# name => [group, what it is for]
our %PRODUCT = (
  'ABLUTE 1001' => [alkaline => 'alkaline CIP cleaner'],
  'SUPER CIP'   => [alkaline => 'alkaline CIP cleaner'],
  'PRIMAX'      => [alkaline => 'alkaline CIP cleaner'],
  'SPECTRA'     => [alkaline => 'alkaline CIP cleaner'],
  'COSMOCLEAN'  => [alkaline => 'alkaline CIP cleaner'],
  'ACID CIP 100' => [acid => 'acid cleaning and descaling of milkstone, beerstone and mineral scale in food, dairy and beverage equipment'],
  'ACID V'       => [acid => 'acid cleaning and descaling of milkstone, beerstone and mineral scale in food, dairy and beverage equipment'],
  'HPC CIP 6600' => [foam => 'foam and open-plant cleaning'],
  'HAD CIP 3200' => [foam => 'foam and open-plant cleaning'],
  'ACIVEX'       => [foam => 'foam and open-plant cleaning'],
  'GRILL CLEAN'  => [heavy => 'heavy-duty and specialised cleaning'],
  'SOIL CLEAN'   => [heavy => 'heavy-duty and specialised cleaning'],
  'REGNEX'       => [heavy => 'heavy-duty and specialised cleaning'],
  'ALL CLEAR'      => [multi => 'general surface and multipurpose cleaning'],
  'ALL CLEAR PLUS' => [multi => 'general surface and multipurpose cleaning'],
  'ABLUTE 150'        => [sanitise => 'high-performance process sanitiser'],
  'ABLUTE 1200'       => [sanitise => 'chlorine-based process sanitiser'],
  'ABLUTE BC-CIP'     => [sanitise => 'quaternary ammonium-based process sanitiser'],
  'ABLUTE PureShield' => [sanitise => 'surface disinfection solution'],
  'ABLUTE HP 100'   => [boost => 'cleaning performance enhancer'],
  'ABLUTE OXIBOOST' => [boost => 'oxidative cleaning performance booster'],
  'ABLUTE ACID HPA' => [boost => 'high-performance acid CIP solution'],
  'ABLUTE HAND CLEAN'      => [support => 'professional hand hygiene solution'],
  'ABLUTE HAND CLEAN PLUS' => [support => 'enhanced professional hand hygiene solution'],
  'DRYSLIDE 240'           => [support => 'conveyor lubrication and process support solution'],
  'MemSafe 01' => [membrane => 'organic fouling performance additive for membrane cleaning'],
  'MemSafe 10' => [membrane => 'alkaline membrane cleaner for routine cleaning'],
  'MemSafe 15' => [membrane => 'heavy-duty alkaline membrane cleaner for recovery cleaning'],
  'MemSafe 05' => [membrane => 'acid scale cleaner for calcium scale and inorganic deposits'],
  'MemSafe 06' => [membrane => 'acid recovery cleaner for milk stone and persistent inorganic deposits'],
  'MemSafe 07' => [membrane => 'enzymatic membrane cleaner for protein films and organic fouling'],
  'MemSafe SP' => [membrane => 'membrane preservation during shutdown and storage'],
  'MEMSAFE 1191' => [ro => 'RO antiscalant'],
  'MEMSAFE 1110' => [ro => 'high-silica scale control'],
  'MEMSAFE 10'   => [ro => 'organic RO cleaner (high pH)'],
  'MEMSAFE 1177' => [ro => 'inorganic RO cleaner (low pH)'],
  'MEMSAFE 1108' => [ro => 'dechlorination (SMBS-based)'],
  'MEMSAFE 21'   => [ro => 'RO biocide and preservative'],
  'MEMSAFE 1111' => [ro => 'RO biocleaner'],
  'BRYKON 1148' => [boiler => 'oxygen scavenger for low-pressure boilers'],
  'BRYKON 2241' => [boiler => 'internal boiler treatment for scale and deposit control'],
  'BRYKON 1184' => [boiler => 'boiler alkalinity and pH (sodium and potassium hydroxide blend)'],
  'BRYKON 1156' => [boiler => 'amine condensate treatment for corrosion control'],
  'BRYKON 1205' => [cooling => 'cooling water corrosion control'],
  'BRYKON 1293' => [cooling => 'cooling water scale and deposit control'],
  'BRYKON 1193' => [cooling => 'cooling water microbiological control'],
  'BRYKON 1135' => [cooling => 'cooling water microbiological control'],
  'BRYKON 1248' => [cooling => 'biodispersant for slime and microbiological deposits'],
  'BRYKON 1100' => [effluent => 'organic coagulant'],
  'BRYKON 1901' => [effluent => 'anionic flocculant (dry, high molecular weight)'],
  'BRYKON 1916' => [effluent => 'cationic flocculant for sludge dewatering'],
  'BRYKLEEN BathClean'   => [hygiene => 'professional bathroom cleaner'],
  'BRYKLEEN Toilet Pro'  => [hygiene => 'professional toilet cleaner'],
  'BRYKLEEN Clear View'  => [hygiene => 'professional glass cleaner'],
  'BRYKLEEN Carpet Max'  => [hygiene => 'professional carpet shampoo'],
  'BRYKLEEN DW-100'      => [hygiene => 'professional dishwash cleaner for hotels, restaurants, canteens and catering'],
  'BRYKLEEN Auto Shine'  => [hygiene => 'car and auto shampoo'],
);

# Brand words: first mention on a page carries the trade mark sign.
our @BRANDS = qw(ABLUTE MemSafe MEMSAFE BRYKON BRYKLEEN PRISTINEPRO DRYSLIDE);

# Guides that must not name a product: nothing on brykonchem.com matches
# (bottle washer, passivation) or the page is informational with no offer.
my %NONE = map { $_ => 1 } qw(
  bottle-washer-chemicals-supplier-pune cip-passivation-chemicals-for-food-plants boiler-descaling-procedure
  top-10-cleaning-chemical-manufacturers-in-pune choosing-the-right-cleaning-chemicals-for-your-food-processing-facility
);

my %PAGE = (
  # Rewritten former forwarding pages (Dec 2026)
  'cleaning-chemical-distributor-in-pune' => ['ALL CLEAR', 'SUPER CIP', 'ABLUTE HP 100'],
  'cleaning-chemicals-distributor-in-pune' => ['BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN Clear View', 'ALL CLEAR', 'ABLUTE HAND CLEAN'],
  'specialty-and-treatment-chemical-manufacturers-in-india' => ['ABLUTE 1001', 'MemSafe 10', 'MEMSAFE 1191', 'BRYKON 2241', 'BRYKON 1205', 'BRYKON 1100'],
  'cleaning-chemicals-supplier-in-mumbai' => ['SUPER CIP', 'ACID CIP 100', 'HPC CIP 6600', 'ABLUTE BC-CIP'],
  'cooling-tower-water-treatment-chemicals' => ['BRYKON 1205', 'BRYKON 1293', 'BRYKON 1248'],
  'cooling-water-treatment-for-industrial-cooling-towers' => ['BRYKON 1293', 'BRYKON 1205', 'BRYKON 1248'],
  'boiler-water-treatment-chemicals-manufacturers-in-pune' => ['BRYKON 1148', 'BRYKON 2241', 'BRYKON 1184'],
  'ro-membrane-cleaning-chemicals-manufacturers-in-pune' => ['MEMSAFE 1177', 'MEMSAFE 10', 'MEMSAFE 1111'],
  'ro-membrane-cleaning-chemicals-for-industrial-systems-in-pune' => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1191'],
  'membrane-cleaning-for-dairy-industry' => ['MemSafe 07', 'MemSafe 10', 'MemSafe 01'],
  'alkaline-cleaning-in-dairy' => ['ABLUTE 1001', 'SUPER CIP', 'ABLUTE HP 100'],
  'cip-chemicals-for-dairy-plants-in-pune' => ['SUPER CIP', 'ACID CIP 100', 'ABLUTE BC-CIP'],
  'bulk-dairy-cleaning-chemicals-manufacturer-in-india' => ['ABLUTE 1001', 'ACID CIP 100', 'ABLUTE 1200'],
  'food-plant-cleaning-chemicals-in-pune' => ['GRILL CLEAN', 'SOIL CLEAN', 'HPC CIP 6600', 'ALL CLEAR'],
  'bulk-food-factory-cleaning-chemicals-in-pune' => ['HPC CIP 6600', 'ABLUTE BC-CIP', 'ABLUTE PureShield', 'ABLUTE HAND CLEAN'],
  'bulk-hotel-cleaning-chemicals-in-pune' => ['BRYKLEEN DW-100', 'GRILL CLEAN', 'ALL CLEAR', 'ABLUTE HAND CLEAN'],
  'hospitality-cleaning-chemicals-dealer-in-pune' => ['BRYKLEEN DW-100', 'GRILL CLEAN', 'ABLUTE PureShield', 'ABLUTE HAND CLEAN'],
  'how-to-clean-a-food-conveyor-belt-step-by-step-procedure' => ['HPC CIP 6600', 'ALL CLEAR PLUS', 'ABLUTE BC-CIP'],
  'bulk-canteen-cleaning-chemicals-in-hinjewadi' => ['BRYKLEEN DW-100', 'SOIL CLEAN', 'ALL CLEAR PLUS', 'ABLUTE HAND CLEAN PLUS'],
  'industrial-etp-chemicals-supplier-in-pune' => ['BRYKON 1916', 'BRYKON 1100'],
  'industrial-water-treatment-chemicals-supplier-in-pune' => ['BRYKON 2241', 'BRYKON 1205', 'MEMSAFE 1191', 'BRYKON 1100'],
  'boiler-descaling-chemical-supplier-pune' => ['BRYKON 2241', 'BRYKON 1184'],
  'oxidizing-vs-non-oxidizing-biocides-for-cooling-water' => ['BRYKON 1193', 'BRYKON 1135', 'BRYKON 1248'],
  'ro-membrane-cleaning-chemicals-for-food-and-beverage-plants' => ['MEMSAFE 1191', 'MEMSAFE 1177', 'MEMSAFE 10', 'MEMSAFE 1108'],
  'alkaline-cleaning-in-dairy-plants-for-fat-and-protein-residues' => ['ABLUTE 1001', 'SUPER CIP', 'ABLUTE HP 100'],
  'alkaline-vs-acid-cip-phase-in-dairy-plants' => ['ABLUTE 1001', 'SUPER CIP', 'ACID CIP 100', 'ACID V'],
  'alkalinity-in-dairy-cleaning-why-it-matters-and-how-to-control-it' => ['SUPER CIP', 'PRIMAX', 'ABLUTE HP 100'],
  'best-cleaning-chemicals-for-conveyor-belts-in-food-processing' => ['HPC CIP 6600', 'ACIVEX', 'ALL CLEAR', 'DRYSLIDE 240'],
  'beverage-cip-chemicals-supplier-in-ranjangaon' => ['ABLUTE 1001', 'ACID CIP 100', 'ACID V', 'ABLUTE 1200'],
  'beverage-plant-cleaning-chemicals-in-hadapsar' => ['HAD CIP 3200', 'ALL CLEAR', 'ACID V', 'ABLUTE 150'],
  'beverage-plant-sanitizer-supplier-in-panvel' => ['ABLUTE 150', 'ABLUTE 1200', 'ABLUTE BC-CIP'],
  'beverage-plant-sanitizer-supplier-in-pune' => ['ABLUTE 150', 'ABLUTE 1200', 'ABLUTE BC-CIP', 'ABLUTE PureShield'],
  'bulk-cleaning-chemicals-supplier-in-mumbai' => ['SUPER CIP', 'ALL CLEAR', 'SOIL CLEAN', 'ABLUTE BC-CIP'],
  'bulk-food-factory-cleaning-chemicals-in-ranjangaon' => ['SUPER CIP', 'HPC CIP 6600', 'ACID CIP 100', 'ABLUTE BC-CIP'],
  'canteen-cleaning-chemicals-in-kharadi-it-park-canteens' => ['BRYKLEEN DW-100', 'ALL CLEAR', 'GRILL CLEAN', 'ABLUTE HAND CLEAN'],
  'cip-acid-cleaner-for-protein-deposits' => ['ACID CIP 100', 'ACID V', 'ABLUTE ACID HPA'],
  'cip-chemical-manufacturer-and-supplier-in-pune' => ['ABLUTE 1001', 'SUPER CIP', 'ACID CIP 100', 'ABLUTE BC-CIP', 'ABLUTE OXIBOOST'],
  'cip-cleaning-chemicals-for-dairy-processing-plants-in-india' => ['ABLUTE 1001', 'SUPER CIP', 'ACID CIP 100', 'ABLUTE BC-CIP'],
  'cip-cleaning-in-food-beverage-processing-plants' => ['PRIMAX', 'SPECTRA', 'ACID V', 'ABLUTE 1200'],
  'cleaning-and-sanitation-in-dairy-industry' => ['SUPER CIP', 'ACID CIP 100', 'ABLUTE 150', 'ABLUTE HAND CLEAN'],
  'cleaning-chemical-manufacturers-in-pune' => ['SUPER CIP', 'ACID CIP 100', 'ABLUTE 1200', 'MemSafe 10', 'BRYKLEEN DW-100'],
  'cleaning-chemicals-distributor-in-maharashtra' => ['ALL CLEAR', 'SUPER CIP', 'ABLUTE 1200', 'BRYKLEEN Toilet Pro'],
  'conveyor-and-floor-cleaning-chemicals-in-talegaon' => ['HPC CIP 6600', 'SOIL CLEAN', 'ALL CLEAR PLUS', 'DRYSLIDE 240'],
  'dairy-cip-chemicals-supplier-in-pune-pune-plant-buyer-guide' => ['ABLUTE 1001', 'SUPER CIP', 'ACID CIP 100', 'ABLUTE BC-CIP'],
  'dairy-cleaning-chemicals-manufacturer-supplier-in-india' => ['COSMOCLEAN', 'ACID CIP 100', 'HPC CIP 6600', 'ABLUTE 150'],
  'dairy-equipment-sanitizer-supplier-pune' => ['ABLUTE 150', 'ABLUTE 1200', 'ABLUTE BC-CIP'],
  'dairy-membrane-cleaning-chemicals-for-nf-and-uf-plants-in-pune' => ['MemSafe 10', 'MemSafe 05', 'MemSafe 06', 'MemSafe 07'],
  'dairy-plant-cleaning-procedures-a-practical-sanitation-checklist' => ['SUPER CIP', 'ACID CIP 100', 'HAD CIP 3200', 'ABLUTE 1200'],
  'floor-cleaning-chemicals-for-manufacturing-plants' => ['SOIL CLEAN', 'ALL CLEAR', 'REGNEX'],
  'food-conveyor-belt-cleaning' => ['HPC CIP 6600', 'ALL CLEAR PLUS', 'ABLUTE PureShield'],
  'food-grade-sanitizer-manufacturers-in-india' => ['ABLUTE 150', 'ABLUTE 1200', 'ABLUTE BC-CIP', 'ABLUTE PureShield'],
  'food-plant-cleaning-chemicals-supplier-in-pune' => ['SUPER CIP', 'HPC CIP 6600', 'ACID V', 'ABLUTE BC-CIP'],
  'hand-hygiene-in-food-plants-wash-stations-and-routine' => ['ABLUTE HAND CLEAN', 'ABLUTE HAND CLEAN PLUS'],
  'hotel-cleaning-chemicals-supplier-what-buyers-should-check' => ['BRYKLEEN DW-100', 'BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN Clear View', 'BRYKLEEN Carpet Max'],
  'hotel-housekeeping-chemicals-supplier-in-pune' => ['BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN Clear View', 'BRYKLEEN Carpet Max'],
  'hotel-housekeeping-chemicals-suppliers-in-mumbai' => ['BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN Clear View', 'BRYKLEEN DW-100'],
  'how-to-choose-an-acid-cip-cleaner-for-mineral-deposit-removal' => ['ACID CIP 100', 'ACID V', 'ABLUTE ACID HPA'],
  'how-to-choose-cleaning-chemicals-for-food-processing-plants' => ['PRIMAX', 'ACID CIP 100', 'HAD CIP 3200', 'ABLUTE BC-CIP'],
  'how-to-choose-the-right-cleaning-chemicals-for-your-business' => ['ALL CLEAR', 'BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN DW-100'],
  'industrial-cleaning-chemicals-dealer-in-pimpri-chinchwad' => ['SOIL CLEAN', 'REGNEX', 'ALL CLEAR PLUS'],
  'industrial-cleaning-chemicals-manufacturers-in-india' => ['SOIL CLEAN', 'REGNEX', 'SUPER CIP', 'MemSafe 15'],
  'ro-membrane-chemicals-for-beverage-plants-in-pune' => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1111'],
  'ro-membrane-cleaning-chemicals' => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1111', 'MEMSAFE 21'],
  'ro-membrane-cleaning-chemicals-supplier-in-pune' => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1111', 'MEMSAFE 1191'],
  'ro-plant-cleaning-chemicals-in-ranjangaon-midc' => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1108', 'MEMSAFE 21'],
  'sanitizer-vs-disinfectant-in-food-industry' => ['ABLUTE 150', 'ABLUTE BC-CIP', 'ABLUTE PureShield'],
  'top-cleaning-chemical-dealers-in-pune' => ['SUPER CIP', 'ALL CLEAR', 'BRYKLEEN DW-100'],
  'top-cleaning-chemicals-for-brewery-industry-in-mumbai' => ['ACID CIP 100', 'SPECTRA', 'ABLUTE OXIBOOST', 'ABLUTE 1200'],
  'what-are-the-5-major-chemical-cleaning-agents' => ['SUPER CIP', 'ACID CIP 100', 'ALL CLEAR', 'ABLUTE 1200'],
  'what-is-clean-in-place-cip-cleaning-and-how-does-it-work' => ['ABLUTE 1001', 'ACID CIP 100', 'ABLUTE BC-CIP', 'ABLUTE HP 100'],
  # restored water-treatment guides (products are woven into the text; the
  # box is only used if a re-publish loses that text)
  'boiler-water-treatment-chemicals-supplier-in-pune' => ['BRYKON 1148', 'BRYKON 2241', 'BRYKON 1184', 'BRYKON 1156'],
  'boiler-water-treatment-chemicals-for-industrial-boilers' => ['BRYKON 1148', 'BRYKON 2241', 'BRYKON 1184', 'BRYKON 1156'],
  'boiler-water-treatment-chemical-supplier-in-india' => ['BRYKON 1148', 'BRYKON 2241', 'BRYKON 1184', 'BRYKON 1156'],
  'boiler-water-treatment-internal-treatment-basics' => ['BRYKON 2241', 'BRYKON 1184'],
  'boiler-oxygen-scavenger-supplier-pune' => ['BRYKON 1148'],
  'boiler-ph-booster-chemical-supplier-pune' => ['BRYKON 1184'],
  'how-to-control-alkalinity-in-boiler-water' => ['BRYKON 1184'],
  'boiler-scale-inhibitor-chemical-supplier-pune' => ['BRYKON 2241'],
  'how-to-choose-boiler-scale-inhibitors-for-your-steam-system' => ['BRYKON 2241'],
  'boiler-corrosion-control-in-pimpri-chinchwad' => ['BRYKON 1148', 'BRYKON 1156'],
  'how-to-reduce-boiler-corrosion-caused-by-dissolved-oxygen' => ['BRYKON 1148', 'BRYKON 1156'],
  'cooling-tower-water-treatment' => ['BRYKON 1205', 'BRYKON 1293', 'BRYKON 1193', 'BRYKON 1135', 'BRYKON 1248'],
  'cooling-tower-chemical-supplier-in-pune' => ['BRYKON 1205', 'BRYKON 1293', 'BRYKON 1193', 'BRYKON 1135', 'BRYKON 1248'],
  'cooling-tower-scale-and-corrosion-control-chemicals' => ['BRYKON 1205', 'BRYKON 1293'],
  'cooling-tower-biocide-chemicals' => ['BRYKON 1193', 'BRYKON 1135'],
  'cooling-tower-biodispersant-supplier-pune' => ['BRYKON 1248'],
  'ro-antiscalant-manufacturers-in-pune' => ['MEMSAFE 1191', 'MEMSAFE 1110'],
  'effluent-treatment-chemicals-supplier-in-pune' => ['BRYKON 1100', 'BRYKON 1901', 'BRYKON 1916'],
  'bulk-effluent-treatment-chemicals-in-india' => ['BRYKON 1100', 'BRYKON 1901', 'BRYKON 1916'],
  'chemicals-used-in-wastewater-treatment' => ['BRYKON 1100', 'BRYKON 1901', 'BRYKON 1916'],
  'coagulant-vs-flocculant-in-wastewater-treatment' => ['BRYKON 1100', 'BRYKON 1901', 'BRYKON 1916'],
  'conveyor-lubricant-supplier-in-talegaon-packaging-lines' => ['DRYSLIDE 240'],
);

# Topic defaults for guides published later (first match on the slug wins).
my @TOPIC = (
  [qr/antiscalant/                           => ['MEMSAFE 1191', 'MEMSAFE 1110']],
  [qr/boiler/                                => ['BRYKON 1148', 'BRYKON 2241', 'BRYKON 1184', 'BRYKON 1156']],
  [qr/cooling/                               => ['BRYKON 1205', 'BRYKON 1293', 'BRYKON 1248']],
  [qr/effluent|wastewater|\betp\b|coagulant|flocculant/ => ['BRYKON 1100', 'BRYKON 1901', 'BRYKON 1916']],
  [qr/lubricant/                             => ['DRYSLIDE 240']],
  [qr/\bro\b/                                => ['MEMSAFE 10', 'MEMSAFE 1177', 'MEMSAFE 1111']],
  [qr/membrane|\buf\b|\bnf\b/                => ['MemSafe 10', 'MemSafe 05', 'MemSafe 07']],
  [qr/hand/                                  => ['ABLUTE HAND CLEAN', 'ABLUTE HAND CLEAN PLUS']],
  [qr/hotel|housekeeping|hospitality/        => ['BRYKLEEN BathClean', 'BRYKLEEN Toilet Pro', 'BRYKLEEN Clear View']],
  [qr/canteen|kitchen|dishwash/              => ['BRYKLEEN DW-100', 'ALL CLEAR']],
  [qr/sanitizer|sanitiser|disinfect/         => ['ABLUTE 150', 'ABLUTE 1200', 'ABLUTE BC-CIP']],
  [qr/acid|descal|mineral/                   => ['ACID CIP 100', 'ACID V']],
  [qr/floor|degreas|heavy/                   => ['SOIL CLEAN', 'ALL CLEAR']],
  [qr/conveyor|belt/                         => ['HPC CIP 6600', 'ALL CLEAR PLUS']],
  [qr/cip|dairy|beverage|brewery|food/       => ['ABLUTE 1001', 'SUPER CIP', 'ACID CIP 100', 'ABLUTE BC-CIP']],
);

# Product names for a guide (empty list = no box).
sub products_for {
  my ($slug) = @_;
  return () if $NONE{$slug};
  return @{ $PAGE{$slug} } if $PAGE{$slug};
  return topic_products($slug);
}

# Products of the first product family whose topic words appear in a text
# (slug, title or H1). Empty list = the text matches no product family.
sub topic_products {
  my ($w) = @_;
  $w = lc($w // '');
  $w =~ s/-/ /g;
  for (@TOPIC) { return @{ $_->[1] } if $w =~ $_->[0] }
  return ();
}

1;
