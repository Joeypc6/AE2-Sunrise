use super::*;
use mod_api::serde_json;
use mod_api::{Ingredient, Recipe, RecipeJsonError};

/// Serves recipe files and two tags, each tag with an item only the tag can name.
struct Stub(Vec<(&'static str, &'static str)>);

impl mod_api::prelude::RecipesHost for Stub {
    fn recipes_of_type(&self, kind: &str) -> Arc<[Recipe]> {
        assert_eq!(kind, REACTION);
        self.0
            .iter()
            .map(|(name, json)| {
                let json: Value = serde_json::from_str(json).unwrap();
                Recipe::new(format!("advanced_ae:{name}"), REACTION, Arc::new(json))
            })
            .collect()
    }

    fn recipe_ingredient(&self, json: &str) -> Result<Option<Ingredient>, RecipeJsonError> {
        let items: &[&str] = match json {
            r##""#c:dusts/redstone""## => &["minecraft:redstone", "test:redstone"],
            r##""#c:certus_quartz_dusts""## => &["ae2:certus_quartz_dust"],
            _ => return Ok(None),
        };
        Ok(Some(Ingredient::of(items.iter().map(|i| (*i).to_owned()).collect())))
    }
}

impl Host for Stub {}
mod_api::impl_host_areas!(Stub, except(recipes));

const CERTUSCHARGER: &str = r##"{"type":"advanced_ae:reaction","energy":1300000,
    "fluid":{"fluidStack":{"Amount":1000,"FluidName":"minecraft:water"}},
    "input_items":[{"amount":64,"ingredient":"ae2:certus_quartz_crystal"}],
    "output":{"#":64,"#c":"ae2:i","id":"ae2:charged_certus_quartz_crystal"}}"##;

struct Expected {
    name: &'static str,
    json: &'static str,
    inputs: &'static [(&'static str, u32)],
    fluid: (&'static str, i32),
    output: (&'static str, u32),
    energy: i64,
}

const CHARGED: &str = "ae2:charged_certus_quartz_crystal";
const WATER: &str = "minecraft:water";

const SLICE1: [Expected; 11] = [
    Expected {
        name: "certuscharger",
        json: CERTUSCHARGER,
        inputs: &[("ae2:certus_quartz_crystal", 64)],
        fluid: (WATER, 1000),
        output: (CHARGED, 64),
        energy: 1_300_000,
    },
    Expected {
        name: "quartzcrystal",
        json: r##"{"type":"advanced_ae:reaction","energy":50000,
            "fluid":{"fluidStack":{"Amount":500,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":16,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":16,"ingredient":"#c:certus_quartz_dusts"}],
            "output":{"#":64,"#c":"ae2:i","id":"ae2:certus_quartz_crystal"}}"##,
        inputs: &[(CHARGED, 16), ("ae2:certus_quartz_dust", 16)],
        fluid: (WATER, 500),
        output: ("ae2:certus_quartz_crystal", 64),
        energy: 50_000,
    },
    Expected {
        name: "fluixcrystals",
        json: r##"{"type":"advanced_ae:reaction","energy":200000,
            "fluid":{"fluidStack":{"Amount":500,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":16,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":16,"ingredient":"minecraft:redstone"},
                           {"amount":16,"ingredient":"minecraft:quartz"}],
            "output":{"#":64,"#c":"ae2:i","id":"ae2:fluix_crystal"}}"##,
        inputs: &[(CHARGED, 16), ("minecraft:redstone", 16), ("minecraft:quartz", 16)],
        fluid: (WATER, 500),
        output: ("ae2:fluix_crystal", 64),
        energy: 200_000,
    },
    Expected {
        name: "fluixcrystalfromdust",
        json: r##"{"type":"advanced_ae:reaction","energy":100000,
            "fluid":{"fluidStack":{"Amount":500,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":32,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":32,"ingredient":"ae2:fluix_dust"}],
            "output":{"#":64,"#c":"ae2:i","id":"ae2:fluix_crystal"}}"##,
        inputs: &[(CHARGED, 32), ("ae2:fluix_dust", 32)],
        fluid: (WATER, 500),
        output: ("ae2:fluix_crystal", 64),
        energy: 100_000,
    },
    Expected {
        name: "damagedbudding",
        json: r##"{"type":"advanced_ae:reaction","energy":100000,
            "fluid":{"fluidStack":{"Amount":1000,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":8,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":8,"ingredient":"ae2:quartz_block"}],
            "output":{"#":8,"#c":"ae2:i","id":"ae2:damaged_budding_quartz"}}"##,
        inputs: &[(CHARGED, 8), ("ae2:quartz_block", 8)],
        fluid: (WATER, 1000),
        output: ("ae2:damaged_budding_quartz", 8),
        energy: 100_000,
    },
    Expected {
        name: "chippedbudding",
        json: r##"{"type":"advanced_ae:reaction","energy":200000,
            "fluid":{"fluidStack":{"Amount":1000,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":8,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":8,"ingredient":"ae2:damaged_budding_quartz"}],
            "output":{"#":8,"#c":"ae2:i","id":"ae2:chipped_budding_quartz"}}"##,
        inputs: &[(CHARGED, 8), ("ae2:damaged_budding_quartz", 8)],
        fluid: (WATER, 1000),
        output: ("ae2:chipped_budding_quartz", 8),
        energy: 200_000,
    },
    Expected {
        name: "flawedbudding",
        json: r##"{"type":"advanced_ae:reaction","energy":300000,
            "fluid":{"fluidStack":{"Amount":1000,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":8,"ingredient":"ae2:charged_certus_quartz_crystal"},
                           {"amount":8,"ingredient":"ae2:chipped_budding_quartz"}],
            "output":{"#":8,"#c":"ae2:i","id":"ae2:flawed_budding_quartz"}}"##,
        inputs: &[(CHARGED, 8), ("ae2:chipped_budding_quartz", 8)],
        fluid: (WATER, 1000),
        output: ("ae2:flawed_budding_quartz", 8),
        energy: 300_000,
    },
    Expected {
        name: "singularity",
        json: r##"{"type":"advanced_ae:reaction","energy":1000000,
            "fluid":{"fluidStack":{"Amount":100,"FluidName":"minecraft:lava"}},
            "input_items":[{"amount":64,"ingredient":"ae2:matter_ball"}],
            "output":{"#":1,"#c":"ae2:i","id":"ae2:singularity"}}"##,
        inputs: &[("ae2:matter_ball", 64)],
        fluid: ("minecraft:lava", 100),
        output: ("ae2:singularity", 1),
        energy: 1_000_000,
    },
    Expected {
        name: "logic_processor_chamber",
        json: r##"{"type":"advanced_ae:reaction","energy":20000,
            "fluid":{"fluidStack":{"Amount":100,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":4,"ingredient":"ae2:printed_logic_processor"},
                           {"amount":4,"ingredient":"ae2:printed_silicon"},
                           {"amount":4,"ingredient":"#c:dusts/redstone"}],
            "output":{"#":4,"#c":"ae2:i","id":"ae2:logic_processor"}}"##,
        inputs: &[("ae2:printed_logic_processor", 4), ("ae2:printed_silicon", 4), ("test:redstone", 4)],
        fluid: (WATER, 100),
        output: ("ae2:logic_processor", 4),
        energy: 20_000,
    },
    Expected {
        name: "calculation_processor_chamber",
        json: r##"{"type":"advanced_ae:reaction","energy":20000,
            "fluid":{"fluidStack":{"Amount":100,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":4,"ingredient":"ae2:printed_calculation_processor"},
                           {"amount":4,"ingredient":"ae2:printed_silicon"},
                           {"amount":4,"ingredient":"#c:dusts/redstone"}],
            "output":{"#":4,"#c":"ae2:i","id":"ae2:calculation_processor"}}"##,
        inputs: &[("ae2:printed_calculation_processor", 4), ("ae2:printed_silicon", 4), ("test:redstone", 4)],
        fluid: (WATER, 100),
        output: ("ae2:calculation_processor", 4),
        energy: 20_000,
    },
    Expected {
        name: "engineering_processor_chamber",
        json: r##"{"type":"advanced_ae:reaction","energy":20000,
            "fluid":{"fluidStack":{"Amount":100,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":4,"ingredient":"ae2:printed_engineering_processor"},
                           {"amount":4,"ingredient":"ae2:printed_silicon"},
                           {"amount":4,"ingredient":"#c:dusts/redstone"}],
            "output":{"#":4,"#c":"ae2:i","id":"ae2:engineering_processor"}}"##,
        inputs: &[("ae2:printed_engineering_processor", 4), ("ae2:printed_silicon", 4), ("test:redstone", 4)],
        fluid: (WATER, 100),
        output: ("ae2:engineering_processor", 4),
        energy: 20_000,
    },
];

fn parsed(json: &str) -> Result<Reaction, &'static str> {
    parse(&Stub(Vec::new()), "advanced_ae:test", &serde_json::from_str(json).unwrap())
}

#[test]
fn every_slice1_file_parses() {
    for want in &SLICE1 {
        let got = parsed(want.json).unwrap_or_else(|field| panic!("{}: bad {field}", want.name));
        assert_eq!(got.inputs.len(), want.inputs.len(), "{}", want.name);
        for (input, (item, amount)) in got.inputs.iter().zip(want.inputs) {
            assert!(input.ids.contains(*item), "{}: {item} not in {:?}", want.name, input.ids);
            assert_eq!(input.amount, *amount, "{}", want.name);
        }
        assert_eq!((got.fluid.fluid.as_str(), got.fluid.amount), want.fluid, "{}", want.name);
        assert_eq!(got.output, Output::Item { id: want.output.0.into(), count: want.output.1 }, "{}", want.name);
        assert_eq!(got.energy, want.energy, "{}", want.name);
    }
}

#[test]
fn load_sorts_by_id_and_skips_a_file_without_energy() {
    const NO_ENERGY: &str = r##"{"type":"advanced_ae:reaction",
        "fluid":{"fluidStack":{"Amount":1000,"FluidName":"minecraft:water"}},
        "input_items":[{"amount":64,"ingredient":"ae2:certus_quartz_crystal"}],
        "output":{"#":64,"#c":"ae2:i","id":"ae2:charged_certus_quartz_crystal"}}"##;
    assert_eq!(parsed(NO_ENERGY).unwrap_err(), "energy");
    let host = Stub(vec![("b", CERTUSCHARGER), ("broken", NO_ENERGY), ("a", CERTUSCHARGER)]);
    let ids: Vec<String> = load(&host).into_iter().map(|r| r.id).collect();
    assert_eq!(ids, ["advanced_ae:a", "advanced_ae:b"]);
}

#[test]
fn bad_fields_are_named() {
    let good: Value = serde_json::from_str(CERTUSCHARGER).unwrap();
    for (pointer, bad, field) in [
        ("/input_items/0/amount", Value::from(0), "input_items.amount"),
        ("/input_items/0/ingredient", Value::from("#c:unknown"), "input_items.ingredient"),
        ("/fluid/fluidStack/Amount", Value::from("1000"), "fluid.fluidStack.Amount"),
        ("/fluid/fluidStack/FluidName", Value::from(""), "fluid.fluidStack.FluidName"),
        ("/output/#c", Value::from("ae2:x"), "output.#c"),
        ("/output/#", Value::from(-1), "output.#"),
    ] {
        let mut json = good.clone();
        *json.pointer_mut(pointer).unwrap() = bad;
        assert_eq!(parse(&Stub(Vec::new()), "advanced_ae:test", &json).unwrap_err(), field, "{pointer}");
    }
}

#[test]
fn ingredients_take_every_form() {
    let host = Stub(Vec::new());
    let ids = |json: &str| {
        ingredient_ids(&host, &serde_json::from_str(json).unwrap()).map(|ids| {
            let mut ids: Vec<String> = ids.into_iter().collect();
            ids.sort();
            ids
        })
    };
    let redstone = Some(vec!["minecraft:redstone".to_owned(), "test:redstone".to_owned()]);
    assert_eq!(ids(r##""#c:dusts/redstone""##), redstone);
    assert_eq!(ids(r#"{"tag":"c:dusts/redstone"}"#), redstone);
    assert_eq!(ids(r#""quartz""#), Some(vec!["minecraft:quartz".to_owned()]));
    assert_eq!(ids(r#"{"item":"ae2:silicon"}"#), Some(vec!["ae2:silicon".to_owned()]));
    assert_eq!(
        ids(r##"["ae2:silicon",{"item":"minecraft:quartz"},{"tag":"c:certus_quartz_dusts"}]"##),
        Some(vec!["ae2:certus_quartz_dust".to_owned(), "ae2:silicon".to_owned(), "minecraft:quartz".to_owned()])
    );
    for bad in [r#""""#, "[]", "5", "{}", r#"["ae2:silicon",5]"#, r##""#c:unknown""##] {
        assert_eq!(ids(bad), None, "{bad}");
    }
}

#[test]
fn a_fluid_output_parses() {
    let quantum_infusion = parsed(
        r##"{"type":"advanced_ae:reaction","energy":20000,
            "fluid":{"fluidStack":{"Amount":4000,"FluidName":"minecraft:water"}},
            "input_items":[{"amount":1,"ingredient":{"item":"advanced_ae:quantum_infused_dust"}}],
            "output":{"#":1000,"#c":"ae2:f","id":"advanced_ae:quantum_infusion_source"}}"##,
    )
    .unwrap();
    assert_eq!(quantum_infusion.output, Output::Fluid { id: "advanced_ae:quantum_infusion_source".into(), amount: 1000 });
}

#[test]
fn each_item_input_must_sit_in_one_slot() {
    let all = [parsed(CERTUSCHARGER).unwrap()];
    let quartz = "ae2:certus_quartz_crystal";
    let water = Some((WATER, 1000));
    assert!(find(&all, &[Some((quartz, 32)), Some((quartz, 32))], water).is_none());
    assert!(find(&all, &[None, Some((quartz, 64))], water).is_some());
    assert!(find(&all, &[Some((quartz, 64))], Some((WATER, 999))).is_none());
    assert!(find(&all, &[Some((quartz, 64))], Some(("minecraft:lava", 1000))).is_none());
    assert!(find(&all, &[Some((quartz, 64))], None).is_none());
}

#[test]
fn the_first_match_wins() {
    let all = load(&Stub(vec![("b", CERTUSCHARGER), ("a", CERTUSCHARGER)]));
    let slots = [Some(("ae2:certus_quartz_crystal", 64))];
    assert_eq!(find(&all, &slots, Some((WATER, 1000))).unwrap().id, "advanced_ae:a");
}

fn six_of_a() -> Reaction {
    Reaction {
        id: "advanced_ae:test".into(),
        inputs: vec![ItemInput { ids: HashSet::from(["test:a".to_owned()]), amount: 6 }],
        fluid: FluidInput { fluid: WATER.into(), amount: 100 },
        output: Output::Item { id: "test:b".into(), count: 1 },
        energy: 1,
    }
}

#[test]
fn consume_walks_the_matching_slots() {
    let stack = |id: &str, count| Some((id.to_owned(), count));
    let mut items = [stack("test:a", 4), stack("test:other", 9), None, stack("test:a", 4)];
    let mut fluid = Some((WATER.to_owned(), 250));
    consume(&six_of_a(), &mut items, &mut fluid);
    assert_eq!(items, [None, stack("test:other", 9), None, stack("test:a", 2)]);
    assert_eq!(fluid, Some((WATER.to_owned(), 150)));

    let mut fluid = Some((WATER.to_owned(), 100));
    consume(&six_of_a(), &mut items, &mut fluid);
    assert_eq!(fluid, None);
}

#[test]
fn only_recipe_items_are_ingredients() {
    let all = [six_of_a()];
    assert!(is_ingredient(&all, "test:a"));
    assert!(!is_ingredient(&all, "test:b"));
}

#[test]
fn the_cache_holds_until_forgotten_and_never_keeps_an_empty_list() {
    forget_all();
    let empty = Stub(Vec::new());
    let full = Stub(vec![("certuscharger", CERTUSCHARGER)]);
    assert!(all(&empty).is_empty());
    assert_eq!(all(&full).len(), 1);
    assert_eq!(all(&empty).len(), 1);
    forget_all();
    assert!(all(&empty).is_empty());
}
