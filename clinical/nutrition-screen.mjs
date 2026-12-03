/** Laboratorio, no diagnóstico ni decisión terapéutica. Criterios OMS 6–59 meses; validar protocolo institucional. Z ya calculado, PBM mm, edema bilateral con fóvea confirmado. */
export function screenNutrition({ageMonths,whz,muacMm,bilateralPittingOedema}){
 const validAge=Number.isInteger(ageMonths)&&ageMonths>=6&&ageMonths<60;
 if(!validAge)return {status:"fuera_de_alcance",signals:[],missing:[],review:true};
 const validZ=typeof whz==="number"&&Number.isFinite(whz)&&whz>=-5&&whz<=5;
 const validM=typeof muacMm==="number"&&Number.isFinite(muacMm)&&muacMm>0;
 const validE=typeof bilateralPittingOedema==="boolean";
 const missing=[...(!validZ?["Z P/T o P/L válido"]:[]),...(!validM?["PBM en mm válido"]:[]),...(!validE?["Edema bilateral con fóvea evaluado"]:[])];
 const severe=[],moderate=[];
 if(validZ){if(whz < -3)severe.push("Z P/T o P/L < −3");else if(whz < -2)moderate.push("Z P/T o P/L entre −3 y −2");}
 if(validM){if(muacMm < 115)severe.push("PBM < 115 mm");else if(muacMm < 125)moderate.push("PBM entre 115 y 124.999 mm");}
 if(bilateralPittingOedema===true)severe.push("Edema bilateral con fóvea");
 const status=severe.length?"criterio_grave":moderate.length?"criterio_moderado":missing.length?"incompleto":"sin_criterio_detectado";
 return {status,signals:[...severe,...moderate],missing,review:true};
}
