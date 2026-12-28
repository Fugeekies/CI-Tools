#!/usr/bin/env perl
# Vérifie un guide en plusieurs langues : un dossier par langue, les mêmes pages dans chacun.
# Usage : perl check_guide.pl DEPOT DOSSIER_DU_GUIDE     (exemple : perl check_guide.pl . docs/guide)
# Aucune dépendance : seulement les modules livrés avec Perl.
use strict;
use warnings;
use utf8;
use Encode qw(encode decode);
use File::Spec::Functions qw(catfile);
binmode STDOUT, ':encoding(UTF-8)';

my ($racine, $guide) = map { decode('UTF-8', $_) } @ARGV;
defined $guide or die "Usage : check_guide.pl DEPOT DOSSIER_DU_GUIDE\n";
$guide =~ s{^\./|/+$}{}g;
my $erreurs = 0;

sub erreur {
    my ($fichier, $ligne, $texte) = @_;
    print "::error file=$fichier,line=$ligne\::$fichier:$ligne : $texte\n";
    $erreurs++;
}
sub chemin { encode('UTF-8', catfile($racine, $_[0])) }
sub contenu {
    my ($fichier) = @_;
    open my $f, '<:raw', chemin($fichier) or die "$fichier illisible : $!\n";
    my @lignes = split /\r?\n/, decode('UTF-8', do { local $/; <$f> } // '');
    return @lignes;
}
sub dossier {
    opendir my $d, chemin($_[0]) or return;
    return sort grep { !/^\./ } map { decode('UTF-8', $_) } readdir $d;
}

# Lignes hors des blocs de code : [numéro, texte].
my %lues;
sub texte {
    my ($fichier) = @_;
    return @{ $lues{$fichier} } if $lues{$fichier};
    my ($bloc, $n, @texte) = ('', 0);
    for my $ligne (contenu($fichier)) {
        $n++;
        if ($ligne =~ /^\s{0,3}(`{3,}|~{3,})/) {
            if (!$bloc) { $bloc = $1 } elsif (index($1, $bloc) == 0) { $bloc = '' }
            next;
        }
        push @texte, [$n, $ligne] unless $bloc;
    }
    $lues{$fichier} = \@texte;
    return @texte;
}

# Ancres que GitHub donne aux titres : minuscules, sans ponctuation, espaces en tirets, « -1 » pour un doublon.
my %ancres;
sub ancres {
    my ($fichier) = @_;
    return $ancres{$fichier} if $ancres{$fichier};
    my (%a, %vus);
    for (texte($fichier)) {
        my $ligne = $_->[1];
        $a{$1} = 1 while $ligne =~ /<a\s[^>]*\b(?:id|name)="([^"]+)"/g;
        next unless $ligne =~ /^\s{0,3}#{1,6}\s+(.*?)(?:\s+#+)?\s*$/;
        my $titre = $1;
        $titre =~ s/!?\[([^\]]*)\]\([^)]*\)/$1/g;
        $titre =~ s/<[^>]+>//g;
        $titre = lc $titre;
        $titre =~ s/[^\p{L}\p{M}\p{N}_\- ]//g;
        $titre =~ tr/ /-/;
        my $rang = $vus{$titre}++;
        $a{ $rang ? "$titre-$rang" : $titre } = 1;
    }
    return $ancres{$fichier} = \%a;
}

my %pages;
for my $langue (dossier($guide)) {
    my %p = map { $_ => 1 } grep { /\.md$/ } dossier("$guide/$langue");
    $pages{$langue} = \%p if %p;
}
my @langues = sort keys %pages;
if (@langues < 2) {
    print "::error::Moins de deux langues dans « $guide » : un dossier par langue est attendu.\n";
    exit 1;
}

# 1. Les mêmes pages dans toutes les langues, avec un sommaire.
my %toutes = ('README.md' => 1, map { %{ $pages{$_} } } @langues);
for my $langue (@langues) {
    for my $page (sort keys %toutes) {
        erreur("$guide/$langue/$page", 1, "page absente en « $langue »") unless $pages{$langue}{$page};
    }
}

# 2. Chaque page commence par le sélecteur : un lien vers les autres langues, la langue de la page en gras.
# Le nom d'une langue est celui que les liens emploient le plus souvent.
my %noms;
for my $langue (@langues) {
    for my $page (keys %{ $pages{$langue} }) {
        my $premiere = (contenu("$guide/$langue/$page"))[0] // '';
        while ($premiere =~ m{\[([^\]]+)\]\(\.\./([^/)]+)/[^)]+\)}g) { $noms{$2}{$1}++ }
    }
}
my %nom;
for my $langue (@langues) {
    my $n = $noms{$langue} || {};
    ($nom{$langue}) = sort { $n->{$b} <=> $n->{$a} || $a cmp $b } keys %$n;
    $nom{$langue} //= $langue;
}
for my $langue (@langues) {
    for my $page (sort keys %{ $pages{$langue} }) {
        my $fichier = "$guide/$langue/$page";
        my $premiere = (contenu($fichier))[0] // '';
        for my $autre (@langues) {
            my $attendu = $autre eq $langue ? "**$nom{$autre}**" : "[$nom{$autre}](../$autre/$page)";
            erreur($fichier, 1, "le sélecteur de langue n'a pas $attendu") if index($premiere, $attendu) < 0;
        }
        erreur($fichier, 1, "pas de lien vers le sommaire (README.md)")
            if $page ne 'README.md' && index($premiere, '](README.md)') < 0;
    }
}

# 3. Le README du dépôt mène au guide de chaque langue.
my $accueil = -f chemin('README.md');
if ($accueil) {
    my $lignes = join "\n", map { $_->[1] } texte('README.md');
    for my $langue (@langues) {
        erreur('README.md', 1, "pas de lien vers $guide/$langue/README.md")
            unless $lignes =~ m{\]\((?:\./)?\Q$guide/$langue/README.md\E[)#]};
    }
} else {
    erreur('README.md', 1, 'fichier absent');
}

# 4. Les liens et les ancres du guide et du README mènent quelque part. Les adresses web ne sont pas appelées.
my $liens = 0;
for my $fichier (($accueil ? 'README.md' : ()), map { my $l = $_; map { "$guide/$l/$_" } sort keys %{ $pages{$l} } } @langues) {
    my ($parent) = $fichier =~ m{^(.*)/};
    for (texte($fichier)) {
        my ($n, $ligne) = @$_;
        $ligne =~ s/(`+)(?!`).*?(?<!`)\1(?!`)//g;
        my @cibles = $ligne =~ /\]\(\s*<?([^)\s>]+)/g;
        push @cibles, $ligne =~ /<(?:a|img)\s[^>]*?\b(?:href|src)="([^"]+)"/g;
        for my $cible (@cibles) {
            next if $cible =~ m{^(?:[a-z][a-z0-9+.-]*:|//)}i;
            $liens++;
            my $octets = encode('UTF-8', $cible);
            $octets =~ s/%([0-9A-Fa-f]{2})/chr hex $1/ge;
            my ($chemin, $ancre) = split /#/, decode('UTF-8', $octets), 2;
            $chemin =~ s/\?.*// if defined $chemin;
            my $vise = $fichier;
            if (defined $chemin && length $chemin) {
                my @morceaux;
                for my $m (split m{/}, $chemin =~ m{^/} ? $chemin : defined $parent ? "$parent/$chemin" : $chemin) {
                    next if $m eq '' || $m eq '.';
                    if ($m eq '..' && @morceaux) { pop @morceaux } else { push @morceaux, $m }
                }
                $vise = join '/', @morceaux;
                if (!-e chemin($vise)) { erreur($fichier, $n, "lien cassé : $cible"); next }
            }
            next unless defined $ancre && length $ancre && $vise =~ /\.md$/;
            erreur($fichier, $n, "aucun titre pour l'ancre : $cible") unless ancres($vise)->{$ancre};
        }
    }
}

my $total = scalar keys %toutes;
print "Guide « $guide » : ", scalar(@langues), " langues (@langues), $total pages, $liens liens internes, $erreurs erreur(s).\n";
exit($erreurs ? 1 : 0);
