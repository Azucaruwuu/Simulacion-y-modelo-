# Proyecto: Simulación UNEFA Punto Fijo - Sistema CCTV y Cableado Estructurado

## Descripción del Proyecto
Simulación interactiva en 3D (con soporte/enfoque para vista isométrica o perspectiva orbital) de la sede de la Universidad Nacional Experimental Politécnica de la Fuerza Armada Nacional (UNEFA) en Punto Fijo, estado Falcón. El objetivo principal es modelar, visualizar y evaluar:
- Distribución y campos de visión de cámaras de seguridad CCTV.
- Infraestructura de telecomunicaciones y cableado estructurado (racks, canalizaciones, switches, puntos de red).

---

## Reglas de Desarrollo y Convenciones

### 1. Lenguaje y Tipado
- **Motor:** Godot 4 (GDScript).
- **Tipado Estático Estricto:** Obligatorio en todas las variables, constantes, parámetros de funciones y tipos de retorno:
  ```gdscript
  var camera_id: int = 1
  var is_active: bool = true

  func set_camera_status(p_id: int, p_active: bool) -> void:
      # ...
  ```

### 2. Estructura de Directorios
El proyecto se organiza bajo la raíz `res://` con la siguiente estructura:
- `res://scenes/`: Escenas de niveles, vistas y pantallas (ej. `main.tscn`).
- `res://scripts/`: Scripts globales, controladores lógicos y utilidades.
- `res://components/`: Nodos y subsistemas modulares reutilizables (ej. componentes de cámara, indicadores de red).
- `res://autoloads/`: Singletons y administradores globales registrados en la configuración del proyecto.
- `res://assets/`: Recursos estáticos (modelos 3D, mallas, materiales, texturas, iconos y fuentes).

### 3. Convenciones de Nomenclatura
- **Archivos y carpetas:** Formato `snake_case` (ej. `cctv_camera.tscn`, `network_cable.gd`).
- **Nodos en el SceneTree:** Formato `PascalCase` (ej. `MainCamera`, `CCTVManager`, `NetworkRack`).
- **Nombres de Clases (`class_name`):** Formato `PascalCase`.
- **Funciones y variables:** Formato `snake_case`.
- **Constantes:** Formato `SCREAMING_SNAKE_CASE`.

### 4. Configuración Principal
- **Escena Principal:** `res://scenes/main.tscn` (definida en `project.godot` como `application/run/main_scene`).
