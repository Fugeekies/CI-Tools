#!/usr/bin/env perl
# Transforme des mesures de performance (JSON) en rapport Markdown, le même pour tous les projets.
# Usage : perl report.pl mesures.json > rapport.md     (format décrit dans README.md)
# Aucune dépendance : seulement les modules livrés avec Perl.
use strict;
use warnings;
use utf8;
use JSON::PP;
binmode STDOUT, ':raw:encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

sub arret { print STDERR "::error::Mesures de performance : $_[0]\n"; exit 1 }

@ARGV == 1 or arret('donner un fichier de mesures');
open my $f, '<:raw', $ARGV[0] or arret("fichier illisible ($!)");
my $brut = do { local $/; <$f> } // '';
$brut =~ s/^\xEF\xBB\xBF//;    # marque d'ordre des octets, écrite par certains outils Windows
my $mesures = eval { JSON::PP->new->utf8->decode($brut) } or arret('JSON invalide');
ref $mesures eq 'HASH' or arret('un objet JSON est attendu');

# Un texte tient sur une ligne et ne casse pas le tableau.
sub texte {
    my ($valeur, $ou) = @_;
    defined $valeur && !ref $valeur && $valeur =~ /\S/ or arret("$ou absent");
    $valeur =~ s/\s+/ /g;
    $valeur =~ s/\|/\\|/g;
    return $valeur;
}
sub nombre {
    my ($valeur, $ou) = @_;
    defined $valeur && !ref $valeur && $valeur =~ /^\d+(?:\.\d+)?(?:[eE][-+]?\d+)?$/ or arret("$ou : nombre positif attendu");
    return $valeur + 0;
}
sub duree { $_[0] < 10 ? sprintf('%.3f', $_[0]) : sprintf('%.1f', $_[0]) }
sub memoire { $_[0] < 1024 * 1024 ? sprintf('%.1f Kio', $_[0] / 1024) : sprintf('%.1f Mio', $_[0] / 1024 / 1024) }

my $projet = texte($mesures->{project}, 'project');
my @entete = (
    'Date : ' . texte($mesures->{date}, 'date'),
    'Environnement : ' . join(', ', map { texte($mesures->{$_}, $_) } qw(runtime os)) . ', '
        . nombre($mesures->{processors}, 'processors') . ' processeurs',
);
my $sections = $mesures->{sections};
ref $sections eq 'ARRAY' && @$sections or arret('aucune section');

my @rapport = ("# Rapport de performance $projet", '', map { "- $_" } @entete);
push @rapport, '- Durées en millisecondes. Deux exécutions du même code peuvent varier du simple au double :'
    . ' pour comparer deux versions, les mesurer à la suite sur la même machine.';

for my $section (@$sections) {
    ref $section eq 'HASH' or arret('section illisible');
    my $titre = texte($section->{title}, 'title d\'une section');
    my $liste = $section->{measures};
    ref $liste eq 'ARRAY' && @$liste or arret("section « $titre » sans mesure");
    push @rapport, '', "## $titre", '';
    push @rapport, texte($section->{details}, 'details'), '' if defined $section->{details};

    # La colonne Mémoire n'apparaît que si le projet la mesure.
    my $avec_memoire = grep { ref $_ eq 'HASH' && defined $_->{allocated_bytes} } @$liste;
    push @rapport, '| Mesure | Médiane | P95 | Minimum |' . ($avec_memoire ? ' Mémoire allouée |' : '');
    push @rapport, '|---|---:|---:|---:|' . ($avec_memoire ? '---:|' : '');
    for my $mesure (@$liste) {
        ref $mesure eq 'HASH' or arret("mesure illisible dans « $titre »");
        my $nom = texte($mesure->{name}, "name d'une mesure de « $titre »");
        my ($mediane, $p95, $min) = map { nombre($mesure->{$_}, "$_ de « $nom »") } qw(median_ms p95_ms min_ms);
        $min <= $mediane && $mediane <= $p95 or arret("« $nom » : minimum, médiane et P95 dans le désordre");
        my @cases = ($nom, map { duree($_) } $mediane, $p95, $min);
        push @cases, defined $mesure->{allocated_bytes} ? memoire(nombre($mesure->{allocated_bytes}, "allocated_bytes de « $nom »")) : '–'
            if $avec_memoire;
        push @rapport, '| ' . join(' | ', @cases) . ' |';
    }
}
print join("\n", @rapport), "\n";
