# ILYASS FAST

لعبة سباق سيارات للآيفون مبنية على **Godot 4.8** (Forward+ على Metal).

## المحتوى

- **5 حلبات طويلة** (3 كم فأكثر): حلبة المطر (سماء غائمة ومطر وأسفلت كالمرآة وسياج ولوحات)، قمم الأطلس (ثلج وبحيرة جليدية)، ساحل اللؤلؤ (بحر ونخيل)، مدينة النيون (ليل ومطر، لوحات مضيئة وجسور مشاة وحيتان هولوغرام)، أخاديد الصحراء (أقواس صخرية وكثبان). في كل حلبة معابر ماء يتطاير منها الرذاذ.
- **3 سيارات** (Mercedes-AMG GT3، Ford GT، Bugatti Veyron) مع طلاء لامع وانعكاس الشمس، وترقيات وألوان.
- سباق ضد 5 خصوم، وبطولة من 5 جولات، وكراج. يبدأ السباق نهاراً ثم يغرب ويظلم فتشتعل أضواء السيارات والحلبة.

## مدينة النيون

تُولَّد المدينة من شبكة إحداثيات واحدة (`godot/scripts/city`):

| النظام | الملف |
|---|---|
| CityGenerator (يشغّل الباقي) | `city_generator.gd` |
| الشبكة الموحدة / DistrictSystem | `city_grid.gd` / `district_system.gd` |
| RoadNetwork / IntersectionSystem | `road_network.gd` / `intersection_system.gd` |
| BuildingGenerator / FacadeGenerator | `building_generator.gd` / `facade_generator.gd` |
| SidewalkGenerator / StreetFurniture | `sidewalk_generator.gd` / `street_furniture.gd` |
| CityGeometryManager | `city_geometry.gd` |

الشوارع تنتهي بحواجز عند الحلبة، ولا تقطع طريق السباق. الاختبارات في `godot/tests/city_checks.gd`.

المراحل:

- [x] 1. City Foundation
- [ ] 2. Advanced Buildings
- [ ] 3. Road Environment (جسور وأنفاق ولوحات)
- [ ] 4. Natural Environment
- [ ] 5. Rendering
- [ ] 6. City Simulation (مرور ومشاة وإشارات)
- [ ] 7. Streaming & Optimization

## التحكم (على الشاشة)

الأزرار شفافة بخطوط بيضاء فقط حتى لا تحجب الطريق.

| العنصر | المكان | الوظيفة |
|---|---|---|
| المقود | أسفل اليسار | يستجيب لموضع الإبهام فوراً، ولا توجد قيادة تلقائية |
| الكلتش | فوق المقود | اضغطه والبنزين مضغوط ثم اتركه: ضربة كلتش تبدأ الدريفت |
| البنزين / الفرامل | أسفل اليمين | استمرار الفرامل وأنت واقف = رجوع للخلف |
| القارورة | فوق الفرامل | نيترو؛ مستوى السائل في القارورة هو الشحنة، ويعاد شحنه مع الوقت والدريفت |
| ذراع اليد | يسار الفرامل | فرامل اليد (دريفت) |
| ▲ ▼ | فوق البنزين | غيار يدوي (من الإعدادات) |

## التقنية

- الفيزياء: **Jolt** المدمج في Godot (120 مرة في الثانية) مع نموذج إطارات خاص للدريفت.
- التضاريس: **Terrain3D**، والصخور والأقواس: **Voxel Tools**، والمؤثرات: **Effekseer** (أمثلة المشروع الرسمية).
- أشجار تُبنى فرعاً فرعاً، بلحاء متشقق وطحلب وأوراق تمرر الضوء وتضيء ليلاً.
- خامات Procedural (normal / roughness / AO)، سماء HDR، ضباب طبقي وحجمي (الحجمي على المعالجات التي تدعمه؛ الأقدم مثل A12 تحتفظ بالضباب الطبقي لتفادي [شاشة سوداء](https://github.com/godotengine/godot/issues/126694))، انعكاس مستوي للماء وللطريق المبلل كله (حلبة المطر ومدينة النيون) مع حلقات قطرات المطر، motion blur.
- الأداء: LOD وHLOD، Occlusion Culling، دقة ديناميكية، GPU Instancing، وتكبير زمني (MetalFX أو FSR2). لكل مؤثر ميزانية، ولا تنخفض الجودة إلا حسب عنق الزجاجة (GPU أو CPU). بثّ الخامات (Texture Streaming) غير مفعّل: ما زال تجريبياً في Godot 4.8، وخامات اللعبة مضغوطة (ASTC) وصغيرة.

## البناء

GitHub Actions يبني ملف `ILYASS-FAST.ipa` غير الموقّع (workflow: Build Godot iOS IPA)، وينشره في Releases عند الدمج في `main`. ثبّته بـ **Sideloadly** أو **AltStore**.

للتجربة على الحاسوب:

```bash
bash scripts/fetch_vehicle_assets.sh
bash scripts/fetch_addons.sh
godot --path godot
```

## الحقوق

- "Mercedes AMG GT3 Evo 2020 | www.vecarz.com" من [vecarz](https://sketchfab.com/heynic) برخصة [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) — [المصدر](https://sketchfab.com/3d-models/mercedes-amg-gt3-evo-2020-wwwvecarzcom-39e77243109f4e5cb7134b6f31c8f619). عُدّلت: فصل العجلات وتغيير خامات الطلاء.
- راجع رخص نموذجي Ford وBugatti قبل النشر.
- Mercedes وFord وBugatti وRed Bull علامات تجارية لأصحابها؛ المشروع للاستعمال الشخصي.
- Terrain3D وVoxel Tools وEffekseer برخصة MIT.

مجلد `web/` هو النسخة القديمة (WebGL) ولم يعد يدخل في تطبيق iOS.
