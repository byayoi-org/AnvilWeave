-- Independent language packs declare data under their own ID.
--@ module=true
local aw=reqscript('anvilweave')
aw.register('anvilweave_demo_fr',{
    version='1.54.21',
    requires={anvilweave='^1.54.21',anvilweave_demo='^1.54.21'},
    resource_packs={
        anvilweave_demo={translations={
            fr={jobs='Travaux terminés enregistrés : {count}',
                food_low='Les réserves de nourriture sont faibles. Il reste {count} portions.',
                target='Objectif de stock',stacks='Compter les piles',supply='Type de ressource',
                drink='Boissons',food='Plats préparés',seeds='Graines',fill='Progression du stock',
                stock='État du stock',low='Sous le seuil',enough='Objectif atteint',citizens='Citoyens',
                refresh='Actualiser',refresh_hint='Actualisez les stocks et les citoyens.'},
        }},
    },
})
