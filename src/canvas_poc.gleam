// IMPORTS ---------------------------------------------------------------------

import given
import gleam/dynamic/decode
import gleam/float
import gleam/int
import gleam/list
import gleam/option
import keyboard_shortcuts.{
  Key, KeyDown, Modifier, PreventDefault, Shortcut, install_keyboard_shortcuts,
}
import lustre
import lustre/attribute
import lustre/effect
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/keyed
import lustre/event

// MAIN ------------------------------------------------------------------------

pub fn main() {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)

  Nil
}

// MODEL -----------------------------------------------------------------------

pub opaque type Id(kind) {
  Id(val: Int)
}

pub type BaseShape {
  BaseShape(id: Id(Shape), width: Int, height: Int, x: Int, y: Int)
}

pub type ExtraShape {
  Button(text: String)
  Text(text: String)
}

pub type Shape {
  Shape(base: BaseShape, extra: ExtraShape, selected: Bool)
}

pub type Model {
  Model(
    shapes: List(Shape),
    drag_start: option.Option(DragStart),
    mouse_position: PointFloat,
  )
}

pub type Point {
  Point(x: Int, y: Int)
}

pub type PointFloat {
  PointFloat(x: Float, y: Float)
}

fn init(_) -> #(Model, effect.Effect(Msg)) {
  #(
    Model(
      shapes: list.new(),
      drag_start: option.None,
      mouse_position: PointFloat(0.0, 0.0),
    ),
    effect.from(fn(dispatch) {
      dispatch
      |> install_keyboard_shortcuts(KeyDown, [
        // Cmd+Z on Mac, Ctrl+Z on other platforms
        Shortcut([Key("Backspace")], UserDeletedSelectedShapes, []),
      ])
    }),
  )
}

pub type DragStart {
  DragStart(
    id: Id(Shape),
    mouse_start_x: Float,
    mouse_start_y: Float,
    shape_x_start: Int,
    shape_y_start: Int,
  )
}

// UPDATE ----------------------------------------------------------------------

type Msg {
  UserCreatedShape(ExtraShape)
  UserDeletedSelectedShapes
  UserSelectedShape(Id(Shape))
  UserStartedShapeDrag(DragStart)
  UserStoppedShapeDrag
  MouseMove(client_x: Float, client_y: Float)
  None
}

fn update(model: Model, msg: Msg) -> #(Model, effect.Effect(Msg)) {
  echo model
  let new_model = case msg {
    UserCreatedShape(extra_shape) -> update_create_shape(model, extra_shape)
    UserSelectedShape(id) -> select_shape(model, id)
    UserDeletedSelectedShapes -> delete_selected_shapes(model)
    MouseMove(x, y) -> {
      use drag_data <- given.some(model.drag_start, fn() {
        Model(..model, mouse_position: PointFloat(x, y))
      })
      let delta_x = x -. drag_data.mouse_start_x
      let delta_y = y -. drag_data.mouse_start_y

      let moved =
        move_shape(
          model,
          drag_data.id,
          drag_data.shape_x_start + { delta_x |> float.round },
          drag_data.shape_y_start + { delta_y |> float.round },
        )

      Model(..moved, mouse_position: PointFloat(x, y))
    }
    // move_selected_shape(model, x |> float.round, y |> float.round)
    UserStartedShapeDrag(drag_data) -> {
      use <- given.none(model.drag_start, fn(_) { model })
      Model(..model, drag_start: option.Some(drag_data))
    }
    UserStoppedShapeDrag -> {
      use _ <- given.some(model.drag_start, fn() { model })
      Model(..model, drag_start: option.None)
    }
    None -> model
  }
  #(new_model, effect.none())
}

fn delete_selected_shapes(model: Model) {
  let shapes =
    model.shapes
    |> list.filter(fn(shape) { !shape.selected })
  Model(..model, shapes:, drag_start: model.drag_start)
}

fn make_shape_id(id: Int) -> Id(Shape) {
  Id(id)
}

fn find_selected_shapes(shapes) {
  shapes |> list.filter(fn(shape: Shape) { shape.selected })
}

fn find_shape_by_id(shapes, id) {
  shapes |> list.find(fn(shape: Shape) { shape.base.id == id })
}

fn move_shape(model model: Model, id id, x x, y y) -> Model {
  let shape_res = model.shapes |> find_shape_by_id(id)
  use target_shape <- given.ok(shape_res, fn(_) { model })

  let shapes =
    model.shapes
    |> list.map(fn(shape) {
      case shape.base.id == target_shape.base.id {
        True -> Shape(..shape, base: BaseShape(..shape.base, x:, y:))
        False -> shape
      }
    })
  Model(..model, shapes:, drag_start: model.drag_start)
}

fn select_shape(model: Model, id) {
  let shapes =
    model.shapes
    |> list.map(fn(shape) {
      case shape.base.id == id {
        True -> Shape(..shape, selected: !shape.selected)
        False -> shape
      }
    })
  Model(..model, shapes:, drag_start: model.drag_start)
}

fn update_create_shape(model: Model, extra_shape: ExtraShape) -> Model {
  let new_shape = case extra_shape {
    Button(text) ->
      Shape(
        base: BaseShape(
          id: model.shapes |> list.length |> make_shape_id,
          width: 300,
          height: 100,
          x: 200,
          y: 200,
        ),
        extra: Button(text),
        selected: False,
      )
    Text(text) ->
      Shape(
        base: BaseShape(
          id: model.shapes |> list.length |> make_shape_id,
          width: 200,
          height: 80,
          x: 200,
          y: 200,
        ),
        extra: Text(text),
        selected: False,
      )
  }

  let shapes =
    model.shapes
    |> list.append([new_shape])
  Model(..model, shapes:, drag_start: model.drag_start)
}

// VIEW ------------------------------------------------------------------------

fn view(model: Model) -> Element(Msg) {
  html.div(
    [
      attribute.class("bg-[#303030] w-full min-h-screen text-white"),
      event.on_keydown(fn(key) {
        echo key
        use <- given.that(key == "Delete", fn() { None })
        UserDeletedSelectedShapes
      }),
    ],
    [
      view_sidenav(model),
      view_canvas(model),
    ],
  )
}

fn mouse_move_decoder() {
  use client_x <- decode.field("clientX", decode.float)
  use client_y <- decode.field("clientY", decode.float)
  decode.success(MouseMove(client_x, client_y))
}

// @external(javascript, "./window.ffi.mjs", "on")
// fn on(name: String, handler: decode.Decoder(Msg)) -> attribute.Attribute(Msg)

fn view_canvas(model: Model) {
  keyed.div(
    [
      attribute.class("absolute top-0 left-0 w-full h-full z-0"),
      attribute.id("canvas"),
      event.on("mousemove", mouse_move_decoder()) |> event.throttle(2),
      event.on_mouse_up(UserStoppedShapeDrag),
    ],
    model.shapes
      |> list.map(fn(shape) { view_shape_with_key(shape, model) }),
  )
}

fn view_shape_with_key(shape: Shape, model: Model) {
  echo shape
  let selected_class = case shape.selected {
    True -> "border-blue-500"
    False -> "border-transparent hover:border-blue-300"
  }
  #(
    shape.base.id.val |> int.to_string,
    html.div(
      [
        attribute.class("absolute border cursor-pointer " <> selected_class),
        attribute.styles([
          #("top", shape.base.y |> int.to_string <> "px"),
          #("left", shape.base.x |> int.to_string <> "px"),
          #("width", shape.base.width |> int.to_string <> "px"),
          #("height", shape.base.height |> int.to_string <> "px"),
        ]),
        event.on_click(UserSelectedShape(shape.base.id)),
        event.on_mouse_down(
          UserStartedShapeDrag(DragStart(
            id: shape.base.id,
            mouse_start_x: model.mouse_position.x,
            mouse_start_y: model.mouse_position.y,
            shape_x_start: shape.base.x,
            shape_y_start: shape.base.y,
          )),
        ),
      ],
      [html.text(shape.extra.text)],
    ),
  )
}

fn view_sidenav(_model: Model) -> Element(Msg) {
  html.div(
    [attribute.class("absolute left-0 top-0 w-[200px] h-full bg-zinc-900 z-10")],
    [
      html.div(
        [
          attribute.class(
            "flex h-full gap-4 flex-col items-center justify-center",
          ),
        ],
        [
          view_add_shape_button("Button", Button("Confirm")),
          view_add_shape_button("Text", Text("Double click to edit...")),
        ],
      ),
    ],
  )
}

fn view_add_shape_button(text, extra_shape) {
  html.div(
    [
      attribute.class(
        "hover:opacity-80 cursor-pointer flex items-center justify-center",
      ),
      event.on_click(UserCreatedShape(extra_shape)),
    ],
    [
      html.text("Add " <> text),
    ],
  )
}
