package Markdown;
# Lecture des fichiers Markdown d'un dépôt : lignes hors code, ancres des titres et liens internes.
# Partagé par guide-check et link-check. Aucune dépendance : seulement les modules livrés avec Perl.
use strict;
use warnings;
use utf8;
use Encode qw(encode decode);
use File::Spec::Functions qw(catfile);

# `existe` dit si un chemin du dépôt existe ; par défaut, d'après le disque.
sub new {
    my ($classe, $racine, $existe) = @_;
    my $moi = bless { racine => $racine, erreurs => 0, liens => 0, lues => {}, ancres => {} }, $classe;
    $moi->{existe} = $existe || sub { -e $moi->chemin($_[0]) };
    return $moi;
}

sub erreur {
    my ($moi, $fichier, $ligne, $texte) = @_;
    print "::error file=$fichier,line=$ligne\::$fichier:$ligne : $texte\n";
    $moi->{erreurs}++;
}

sub chemin { my ($moi, $fichier) = @_; return encode('UTF-8', catfile($moi->{racine}, $fichier)) }

sub contenu {
    my ($moi, $fichier) = @_;
    open my $f, '<:raw', $moi->chemin($fichier) or die "$fichier illisible : $!\n";
    my @lignes = split /\r?\n/, decode('UTF-8', do { local $/; <$f> } // '');
    return @lignes;
}

# Lignes hors des blocs de code : [numéro, texte].
sub texte {
    my ($moi, $fichier) = @_;
    return @{ $moi->{lues}{$fichier} } if $moi->{lues}{$fichier};
    my ($bloc, $n, @texte) = ('', 0);
    for my $ligne ($moi->contenu($fichier)) {
        $n++;
        if ($ligne =~ /^\s*(?:>\s*)*(`{3,}|~{3,})/) {
            if (!$bloc) { $bloc = $1 } elsif (index($1, $bloc) == 0) { $bloc = '' }
            next;
        }
        push @texte, [$n, $ligne] unless $bloc;
    }
    $moi->{lues}{$fichier} = \@texte;
    return @texte;
}

# Ancres que GitHub donne aux titres : minuscules, sans ponctuation, espaces en tirets, « -1 » pour un doublon.
sub ancres {
    my ($moi, $fichier) = @_;
    return $moi->{ancres}{$fichier} if $moi->{ancres}{$fichier};
    my (%a, %vus);
    for ($moi->texte($fichier)) {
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
    return $moi->{ancres}{$fichier} = \%a;
}

# Les liens, les images et les ancres d'un fichier mènent quelque part. Les adresses web ne sont pas appelées.
sub verifier_liens {
    my ($moi, $fichier) = @_;
    my ($parent) = $fichier =~ m{^(.*)/};
    for ($moi->texte($fichier)) {
        my ($n, $ligne) = @$_;
        $ligne =~ s/(`+)(?!`).*?(?<!`)\1(?!`)//g;
        my @cibles = $ligne =~ /\]\(\s*<?([^)\s>]+)/g;
        push @cibles, $1 if $ligne =~ /^\s{0,3}\[[^\]^][^\]]*\]:\s*<?([^\s>]+)/;
        push @cibles, $ligne =~ /<(?:a|img)\s[^>]*?\b(?:href|src)="([^"]+)"/g;
        for my $cible (@cibles) {
            next if $cible =~ m{^(?:[a-z][a-z0-9+.-]*:|//)}i;
            $moi->{liens}++;
            my $octets = encode('UTF-8', $cible);
            $octets =~ s/%([0-9A-Fa-f]{2})/chr hex $1/ge;
            my ($chemin, $ancre) = split /#/, decode('UTF-8', $octets), 2;
            $chemin =~ s/\?.*// if defined $chemin;
            my $vise = $fichier;
            if (defined $chemin && length $chemin) {
                my @morceaux;
                for my $m (split m{/}, $chemin =~ m{^/} ? $chemin : defined $parent ? "$parent/$chemin" : $chemin) {
                    next if $m eq '' || $m eq '.';
                    if ($m eq '..' && @morceaux && $morceaux[-1] ne '..') { pop @morceaux } else { push @morceaux, $m }
                }
                $vise = join '/', @morceaux;
                if (length $vise && !$moi->{existe}->($vise)) { $moi->erreur($fichier, $n, "lien cassé : $cible"); next }
            }
            next unless defined $ancre && length $ancre && $vise =~ /\.md$/;
            $moi->erreur($fichier, $n, "aucun titre pour l'ancre : $cible") unless $moi->ancres($vise)->{$ancre};
        }
    }
}

1;
